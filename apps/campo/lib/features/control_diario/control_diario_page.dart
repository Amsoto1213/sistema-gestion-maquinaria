import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/datos_campo/asignacion_campo.dart';
import '../../core/providers.dart';
import '../firma_obra/firma_obra_providers.dart';
import '../firma_obra/firma_obra_repository.dart';
import '../firma_obra/firma_representante_page.dart';
import '../firma_obra/firmas_pendientes_page.dart';
import '../inicio/cerrar_sesion.dart';
import '../items/campos_extra.dart';
import '../items/campos_formulario.dart';
import '../preoperacional/encabezado_preop.dart';
import '../preoperacional/plantilla_preop.dart';
import '../preoperacional/preoperacional_page.dart';
import '../preoperacional/preoperacional_providers.dart';
import '../preoperacional/preoperacional_repository.dart';
import '../preoperacional/preoperacional_resumen_view.dart';
import '../solicitud_combustible/boton_pedir_combustible.dart';
import 'aviso_firmas_pendientes.dart';
import 'aviso_reportes_anteriores.dart';
import 'control_diario_form.dart';
import 'control_diario_providers.dart';
import 'fecha_colombia.dart';
import 'reporte_diario_repository.dart';
import 'reporte_enviado_view.dart';

/// Control diario del operador (HU-11): obra, equipo y fecha bloqueados;
/// la lectura final, la actividad (MTO-PRC-003), standby, novedades y
/// observaciones.
class ControlDiarioPage extends ConsumerStatefulWidget {
  const ControlDiarioPage({super.key});

  @override
  ConsumerState<ControlDiarioPage> createState() => _ControlDiarioPageState();
}

class _ControlDiarioPageState extends ConsumerState<ControlDiarioPage> {
  final _lecturaCtrl = TextEditingController();
  final _otroCtrl = TextEditingController();
  final _observacionesCtrl = TextEditingController();
  final _actividadOtraCtrl = TextEditingController();
  final _reciboCtrl = TextEditingController();
  final _horasStandbyCtrl = TextEditingController();
  final _novedades = <NovedadDiaria>{};
  int? _actividadId;
  bool _actividadOtra = false;

  /// Ítems que agregó la administradora (HU-33).
  List<CampoFormulario> _campos = const [];
  final _respuestas = RespuestasExtra();
  StreamSubscription<List<ConnectivityResult>>? _red;

  bool _cargando = true;
  bool _enviando = false;
  bool _standby = false;
  String? _error;
  AsignacionCampo? _asignacion;
  ReporteDeHoy? _reporte;

  /// El equipo lleva preoperacional (equipo mayor con plantilla).
  bool _llevaPreop = false;
  bool _exigePreop = false;
  PreoperacionalDeHoy? _preop;

  /// Reportes de otros días detenidos (`fallido`): se avisan arriba.
  int _anteriores = 0;

  /// Firmas del reporte que se está llenando (HU-37): rutas en el celular.
  String? _firmaOperario;
  FirmaRepresentante? _representante;
  bool _sinRepresentante = false;

  /// Controles ya hechos a los que les falta la firma de la obra.
  List<ControlSinFirma> _sinFirma = const [];

  @override
  void initState() {
    super.initState();
    _cargar();
    _red = Connectivity().onConnectivityChanged.listen((estados) {
      if (estados.any((e) => e != ConnectivityResult.none)) _alVolverLaRed();
    });
  }

  @override
  void dispose() {
    _red?.cancel();
    _lecturaCtrl.dispose();
    _otroCtrl.dispose();
    _observacionesCtrl.dispose();
    _actividadOtraCtrl.dispose();
    _reciboCtrl.dispose();
    _horasStandbyCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final repo = ref.read(reporteDiarioRepositoryProvider);
    // Primero lo pendiente: así la lectura anterior ya incluye lo enviado.
    await repo.intentarEnviar();
    // Con red trae datos frescos; sin red, lo que quedó guardado.
    final datos = await ref.read(datosCampoRepositoryProvider).obtener();
    final reporte = await repo.reporteDeHoy();
    final anteriores = await repo.fallidosDeOtrosDias();
    final sinFirma = await ref.read(firmaObraRepositoryProvider).pendientes();
    final asignacion = AsignacionCampo.desde(datos);
    final preop = asignacion == null
        ? null
        : await ref.read(preoperacionalRepositoryProvider).deHoy(asignacion.equipoId);
    if (!mounted) return;
    setState(() {
      _asignacion = asignacion;
      _campos = CampoFormulario.de(
        datos,
        CampoFormulario.controlDiario,
        asignacion?.equipoTipo,
        equipoId: asignacion?.equipoId,
      );
      _reporte = reporte;
      _anteriores = anteriores;
      _sinFirma = sinFirma;
      _llevaPreop = PlantillaPreop.desde(datos) != null;
      _exigePreop = exigePreoperacional(datos);
      _preop = preop;
      _cargando = false;
    });
  }

  Future<void> _alVolverLaRed() async {
    final repo = ref.read(reporteDiarioRepositoryProvider);
    await repo.intentarEnviar();
    await _refrescar();
  }

  /// Abre el preoperacional y, al volver, lee de nuevo su estado.
  Future<void> _abrirPreoperacional() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (context) => PreoperacionalPage(
        alTerminar: () => Navigator.of(context).pop(),
        textoSeguir: 'Ir al control diario',
      ),
    ));
    final asignacion = _asignacion;
    if (asignacion == null) return;
    final preop = await ref.read(preoperacionalRepositoryProvider).deHoy(asignacion.equipoId);
    if (!mounted) return;
    setState(() => _preop = preop);
  }

  bool get _equipoNoApto => _preop?.bloqueaEquipo ?? false;

  Future<void> _reintentar() async {
    final repo = ref.read(reporteDiarioRepositoryProvider);
    await repo.reintentarFallidos();
    await _refrescar();
  }

  /// Vuelve a leer el estado del reporte de hoy y de los de otros días.
  Future<void> _refrescar() async {
    final repo = ref.read(reporteDiarioRepositoryProvider);
    final reporte = await repo.reporteDeHoy();
    final anteriores = await repo.fallidosDeOtrosDias();
    final sinFirma = await ref.read(firmaObraRepositoryProvider).pendientes();
    if (!mounted) return;
    setState(() {
      if (reporte != null) _reporte = reporte;
      _anteriores = anteriores;
      _sinFirma = sinFirma;
    });
  }

  String get _etiquetaLectura =>
      _asignacion?.unidad == 'km' ? 'Kilometraje final' : 'Horómetro final';

  String get _etiquetaTrabajado =>
      _asignacion?.unidad == 'km' ? 'Km recorridos' : 'Horas trabajadas';

  String? get _textoTrabajado {
    final lectura = leerLectura(_lecturaCtrl.text);
    final anterior = _asignacion?.lecturaAnterior;
    if (lectura == null || anterior == null || lectura < anterior) return null;
    final trabajado = double.parse((lectura - anterior).toStringAsFixed(1));
    return '$_etiquetaTrabajado: ${formatoLectura(trabajado)}';
  }

  /// Revisa lo escrito. null si falta algo; el mensaje queda en [_error].
  double? _revisar(AsignacionCampo asignacion) {
    final resultado = validarControlDiario(
      lecturaTexto: _lecturaCtrl.text,
      lecturaAnterior: asignacion.lecturaAnterior,
      unidad: asignacion.unidad,
      maxHoras: asignacion.maxHoras,
      novedades: _novedades,
      otroTexto: _otroCtrl.text,
      equipoNoApto: _equipoNoApto,
      hayActividades: asignacion.actividades.isNotEmpty,
      actividadId: _actividadId,
      actividadOtra: _actividadOtra,
      actividadOtraTexto: _actividadOtraCtrl.text,
      huboStandby: _standby,
      horasStandbyTexto: _horasStandbyCtrl.text,
    );
    final error = resultado.error ?? _respuestas.revisar(_campos);
    if (error != null) {
      setState(() => _error = error);
      return null;
    }
    return resultado.lecturaFinal;
  }

  /// Se firma lo que dice el reporte: si cambia, las firmas ya no valen.
  void _cambio() {
    final rutas = [_firmaOperario, _representante?.ruta];
    setState(() {
      _error = rutas.any((r) => r != null) ? 'El reporte cambió. Firmen de nuevo.' : null;
      _firmaOperario = null;
      _representante = null;
    });
    for (final r in rutas) {
      ref.read(capturaAdjuntosProvider).descartar(r);
    }
  }

  Future<void> _firmarOperario() async {
    final asignacion = _asignacion;
    if (asignacion == null || _revisar(asignacion) == null) return;
    final captura = ref.read(capturaAdjuntosProvider);
    final ruta = await captura.firma(context, titulo: 'Su firma');
    if (ruta == null) return;
    final anterior = _firmaOperario;
    setState(() {
      _firmaOperario = ruta;
      _error = null;
    });
    await captura.descartar(anterior);
  }

  Future<void> _firmarRepresentante() async {
    final asignacion = _asignacion;
    if (asignacion == null) return;
    final lectura = _revisar(asignacion);
    if (lectura == null) return;
    final firma = await Navigator.of(context).push(MaterialPageRoute<FirmaRepresentante>(
      builder: (_) => FirmaRepresentantePage(resumen: [
        '${fechaColombiaLegible(DateTime.now())} · ${asignacion.equipoCodigo}',
        '$_etiquetaLectura: ${formatoLectura(lectura)}',
        ?_textoTrabajado,
        'Standby: ${_standby ? '${formatoLectura(leerLectura(_horasStandbyCtrl.text)!)} h' : 'No'}',
      ]),
    ));
    if (firma == null || !mounted) return;
    final anterior = _representante?.ruta;
    setState(() {
      _representante = firma;
      _sinRepresentante = false;
      _error = null;
    });
    await ref.read(capturaAdjuntosProvider).descartar(anterior);
  }

  Future<void> _abrirSinFirma() async {
    final n = await Navigator.of(context).push(
      MaterialPageRoute<int>(builder: (_) => FirmasPendientesPage(controles: _sinFirma)),
    );
    if (n == null || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(n == 1 ? 'Reporte firmado.' : '$n reportes firmados.')));
    await _refrescar();
  }

  Future<void> _enviar() async {
    final asignacion = _asignacion;
    if (asignacion == null) return;
    final lectura = _revisar(asignacion);
    if (lectura == null) return;
    if (_firmaOperario == null) {
      setState(() => _error = 'Falta su firma.');
      return;
    }
    if (_representante == null && !_sinRepresentante) {
      setState(() => _error = 'Falta la firma del representante de la obra.');
      return;
    }
    setState(() {
      _error = null;
      _enviando = true;
    });
    final repo = ref.read(reporteDiarioRepositoryProvider);
    await repo.enviar(
      asignacion: asignacion,
      lecturaFinal: lectura,
      huboStandby: _standby,
      horasStandby: _standby ? leerLectura(_horasStandbyCtrl.text) : null,
      novedades: _novedades,
      novedadOtro: _otroCtrl.text,
      observaciones: _observacionesCtrl.text,
      actividadId: _actividadOtra ? null : _actividadId,
      actividadOtra: _actividadOtra ? _actividadOtraCtrl.text : '',
      recibo: _reciboCtrl.text,
      datosExtra: _respuestas.leer(_campos),
      firmaOperario: _firmaOperario,
      representante: _representante,
    );
    final reporte = await repo.reporteDeHoy();
    final anteriores = await repo.fallidosDeOtrosDias();
    final sinFirma = await ref.read(firmaObraRepositoryProvider).pendientes();
    if (!mounted) return;
    setState(() {
      _reporte = reporte;
      _anteriores = anteriores;
      _sinFirma = sinFirma;
      _enviando = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Control diario'),
        actions: [
          const BotonPedirCombustible(),
          IconButton(
            onPressed: () => cerrarSesionSegura(context, ref),
            icon: const Icon(Icons.logout),
            tooltip: 'Salir',
          ),
        ],
      ),
      body: Column(
        children: [
          if (!_cargando && _anteriores > 0)
            AvisoReportesAnteriores(cantidad: _anteriores, onReintentar: _reintentar),
          if (!_cargando && _sinFirma.isNotEmpty)
            AvisoFirmasPendientes(cantidad: _sinFirma.length, onFirmar: _abrirSinFirma),
          Expanded(child: _cuerpo()),
        ],
      ),
    );
  }

  Widget _cuerpo() {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    final asignacion = _asignacion;
    if (asignacion == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No tiene equipo asignado.\nHable con la administradora.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18),
          ),
        ),
      );
    }
    final reporte = _reporte;
    if (reporte != null) {
      return ReporteEnviadoView(
        reporte: reporte,
        etiquetaLectura: _etiquetaLectura,
        onReintentar: _reintentar,
        onPedirCorreccion: (nota) async {
          final repo = ref.read(reporteDiarioRepositoryProvider);
          final error = await repo.pedirCorreccion(reporte.clientId!, nota);
          if (error == null) await _refrescar();
          return error;
        },
      );
    }
    if (_llevaPreop && _preop == null && _exigePreop) {
      return _PedirPreoperacional(exigido: true, onAbrir: _abrirPreoperacional);
    }
    return _formulario(asignacion);
  }

  Widget _formulario(AsignacionCampo a) {
    final trabajado = _textoTrabajado;
    final preop = _preop;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_llevaPreop && preop == null)
          _PedirPreoperacional(exigido: false, onAbrir: _abrirPreoperacional),
        if (preop != null)
          Card(
            child: ListTile(
              leading: ConceptoChip(concepto: preop.concepto),
              title: const Text('Preoperacional de hoy'),
              subtitle: Text(instruccionPreop(preop)),
              onTap: _abrirPreoperacional,
            ),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Bloqueado(etiqueta: 'Obra', valor: a.obraNombre),
                _Bloqueado(
                  etiqueta: 'Equipo',
                  valor: [a.equipoCodigo, a.equipoDescripcion]
                      .where((s) => s.isNotEmpty)
                      .join(' · '),
                ),
                _Bloqueado(etiqueta: 'Fecha', valor: fechaColombiaLegible(DateTime.now())),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _lecturaCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(fontSize: 24),
          decoration: InputDecoration(labelText: _etiquetaLectura),
          onChanged: (_) => _cambio(),
        ),
        const SizedBox(height: 4),
        Text(
          trabajado ??
              (a.lecturaAnterior == null
                  ? 'Es el primer reporte de este equipo.'
                  : 'Anterior: ${formatoLectura(a.lecturaAnterior!)}'),
          style: const TextStyle(fontSize: 13, color: Colors.black54),
        ),
        if (a.actividades.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('Actividad', style: TextStyle(fontSize: 18)),
          Wrap(
            key: const Key('actividades'),
            spacing: 8,
            children: [
              for (final act in a.actividades)
                ChoiceChip(
                  label: Text(act.nombre),
                  selected: !_actividadOtra && _actividadId == act.id,
                  onSelected: (sel) => setState(() {
                    _actividadId = sel ? act.id : null;
                    _actividadOtra = false;
                    _error = null;
                  }),
                ),
              ChoiceChip(
                key: const Key('actividad-otra'),
                label: const Text('Otra'),
                selected: _actividadOtra,
                onSelected: (sel) => setState(() {
                  _actividadOtra = sel;
                  if (sel) _actividadId = null;
                  _error = null;
                }),
              ),
            ],
          ),
          if (_actividadOtra)
            TextField(
              key: const Key('actividad-otra-texto'),
              controller: _actividadOtraCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: '¿Cuál actividad?'),
              onChanged: (_) => setState(() => _error = null),
            ),
        ],
        const SizedBox(height: 16),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('¿Hubo standby?', style: TextStyle(fontSize: 18)),
          subtitle: Text(_standby ? 'Sí' : 'No'),
          value: _standby,
          onChanged: (v) {
            _standby = v;
            _cambio();
          },
        ),
        if (_standby)
          TextField(
            key: const Key('horas-standby'),
            controller: _horasStandbyCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Horas de standby'),
            onChanged: (_) => _cambio(),
          ),
        const SizedBox(height: 8),
        const Text('Novedades', style: TextStyle(fontSize: 18)),
        Wrap(
          spacing: 8,
          children: [
            for (final n in NovedadDiaria.values)
              if (!_equipoNoApto || novedadesPermitidasNoApto.contains(n))
              FilterChip(
                label: Text(n.etiqueta),
                selected: _novedades.contains(n),
                onSelected: (sel) => setState(() {
                  sel ? _novedades.add(n) : _novedades.remove(n);
                  _error = null;
                }),
              ),
          ],
        ),
        if (_novedades.contains(NovedadDiaria.otro))
          TextField(
            controller: _otroCtrl,
            decoration: const InputDecoration(labelText: '¿Qué pasó?'),
            onChanged: (_) => setState(() => _error = null),
          ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('recibo-control'),
          controller: _reciboCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Recibo N.º (opcional)'),
        ),
        const SizedBox(height: 16),
        CamposExtra(campos: _campos, respuestas: _respuestas, onCambio: () => setState(() => _error = null)),
        TextField(
          controller: _observacionesCtrl,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Observaciones (opcional)'),
        ),
        const SizedBox(height: 20),
        const Text('Firmas', style: TextStyle(fontSize: 18)),
        const SizedBox(height: 8),
        _BotonFirma(
          key: const Key('firmar-operario'),
          firmado: _firmaOperario != null,
          texto: 'Su firma',
          onPressed: _firmarOperario,
        ),
        const SizedBox(height: 8),
        _BotonFirma(
          key: const Key('firmar-obra'),
          firmado: _representante != null,
          texto: 'Firma del representante de la obra',
          onPressed: _firmarRepresentante,
        ),
        if (_representante != null)
          Text(_representante!.nombre, style: const TextStyle(fontSize: 16, color: Colors.black54))
        else
          CheckboxListTile(
            key: const Key('sin-representante'),
            contentPadding: EdgeInsets.zero,
            value: _sinRepresentante,
            onChanged: (v) => setState(() {
              _sinRepresentante = v ?? false;
              _error = null;
            }),
            title: const Text('No está. Firma otro día.'),
          ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 16)),
        ],
        const SizedBox(height: 24),
        SizedBox(
          height: 52,
          child: FilledButton(
            onPressed: _enviando ? null : _enviar,
            child: _enviando
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Enviar', style: TextStyle(fontSize: 18)),
          ),
        ),
      ],
    );
  }
}

/// Botón de una firma: cambia de aspecto cuando ya se firmó.
class _BotonFirma extends StatelessWidget {
  const _BotonFirma({super.key, required this.firmado, required this.texto, required this.onPressed});

  final bool firmado;
  final String texto;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: (firmado ? FilledButton.tonalIcon : OutlinedButton.icon)(
        onPressed: onPressed,
        icon: Icon(firmado ? Icons.check : Icons.draw),
        label: Text(firmado ? 'Firmado (cambiar)' : texto),
      ),
    );
  }
}

class _Bloqueado extends StatelessWidget {
  const _Bloqueado({required this.etiqueta, required this.valor});

  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 70,
            child: Text(etiqueta, style: const TextStyle(color: Colors.black54)),
          ),
          Expanded(child: Text(valor, style: const TextStyle(fontSize: 18))),
          const Icon(Icons.lock_outline, size: 16, color: Colors.black38),
        ],
      ),
    );
  }
}

/// Aviso para hacer primero el preoperacional del día (HU-08 y HU-11).
class _PedirPreoperacional extends StatelessWidget {
  const _PedirPreoperacional({required this.exigido, required this.onAbrir});

  /// true: el control diario no se habilita sin él.
  final bool exigido;
  final VoidCallback onAbrir;

  @override
  Widget build(BuildContext context) {
    final contenido = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          exigido
              ? 'Primero haga el preoperacional del equipo.'
              : 'Haga el preoperacional antes de operar el equipo.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 18),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            onPressed: onAbrir,
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('Hacer preoperacional', style: TextStyle(fontSize: 18)),
          ),
        ),
      ],
    );
    if (exigido) {
      return Center(child: Padding(padding: const EdgeInsets.all(24), child: contenido));
    }
    return Card(child: Padding(padding: const EdgeInsets.all(16), child: contenido));
  }
}
