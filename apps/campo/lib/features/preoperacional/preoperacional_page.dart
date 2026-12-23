import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/adjuntos/boton_firma.dart';
import '../../core/adjuntos/captura.dart';
import '../../core/datos_campo/asignacion_campo.dart';
import '../../core/providers.dart';
import '../control_diario/control_diario_form.dart';
import '../control_diario/fecha_colombia.dart';
import '../inicio/cerrar_sesion.dart';
import '../solicitud_combustible/boton_pedir_combustible.dart';
import 'concepto.dart';
import 'encabezado_preop.dart';
import 'plantilla_preop.dart';
import 'preoperacional_providers.dart';
import 'preoperacional_repository.dart';
import 'preoperacional_resumen_view.dart';

/// Preoperacional del inicio de jornada (HU-08). Funciona sin señal: la
/// plantilla y el encabezado salen de `datos_campo` en caché, el concepto se
/// calcula en el celular y el envío va por la cola.
///
/// [alTerminar]: si viene, se muestra el botón para seguir (p. ej., al
/// control diario). Sin él, esta es la pantalla de inicio del rol.
class PreoperacionalPage extends ConsumerStatefulWidget {
  const PreoperacionalPage({super.key, this.alTerminar, this.textoSeguir, this.pideCombustible = true});

  final VoidCallback? alTerminar;
  final String? textoSeguir;

  /// El mecánico no pide combustible: solo tanquea lo que le autoricen.
  final bool pideCombustible;

  @override
  ConsumerState<PreoperacionalPage> createState() => _PreoperacionalPageState();
}

class _PreoperacionalPageState extends ConsumerState<PreoperacionalPage> {
  final _lecturaCtrl = TextEditingController();
  final _calificaciones = <String, Calificacion>{};
  final _observaciones = <String, TextEditingController>{};

  /// HU-19: foto de cada ítem en M (id del ítem → archivo en el celular).
  final _fotos = <String, String>{};

  /// Ítems en M cuya foto no se pudo tomar porque la cámara no abrió.
  final _sinFoto = <String>{};
  String? _firma;

  /// Ya se entregaron a la cola: los archivos dejan de ser de esta pantalla.
  bool _entregado = false;

  /// Se guarda al iniciar: en dispose ya no se puede leer `ref`.
  late final CapturaAdjuntos _captura = ref.read(capturaAdjuntosProvider);
  StreamSubscription<List<ConnectivityResult>>? _red;

  bool _cargando = true;
  bool _enviando = false;
  String? _error;
  Map<String, dynamic>? _datos;
  AsignacionCampo? _asignacion;
  PlantillaPreop? _plantilla;
  PreoperacionalDeHoy? _deHoy;

  @override
  void initState() {
    super.initState();
    _captura; // se lee aquí, con la pantalla montada
    _cargar();
    _red = Connectivity().onConnectivityChanged.listen((estados) {
      if (estados.any((e) => e != ConnectivityResult.none)) _alVolverLaRed();
    });
  }

  @override
  void dispose() {
    if (!_entregado) {
      // Salió sin enviar: las fotos y la firma no van a ningún reporte.
      for (final ruta in [..._fotos.values, _firma]) {
        unawaited(_captura.descartar(ruta));
      }
    }
    _red?.cancel();
    _lecturaCtrl.dispose();
    for (final c in _observaciones.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cargar() async {
    final repo = ref.read(preoperacionalRepositoryProvider);
    await repo.intentarEnviar();
    final datos = await ref.read(datosCampoRepositoryProvider).obtener();
    final asignacion = AsignacionCampo.desde(datos);
    final deHoy = asignacion == null ? null : await repo.deHoy(asignacion.equipoId);
    if (!mounted) return;
    setState(() {
      _datos = datos;
      _asignacion = asignacion;
      _plantilla = PlantillaPreop.desde(datos);
      _deHoy = deHoy;
      final anterior = asignacion?.lecturaAnterior;
      if (anterior != null && _lecturaCtrl.text.isEmpty) {
        _lecturaCtrl.text = formatoLectura(anterior);
      }
      _cargando = false;
    });
  }

  Future<void> _alVolverLaRed() async {
    final asignacion = _asignacion;
    if (asignacion == null) return;
    final repo = ref.read(preoperacionalRepositoryProvider);
    await repo.intentarEnviar();
    final deHoy = await repo.deHoy(asignacion.equipoId);
    if (!mounted || deHoy == null) return;
    setState(() => _deHoy = deHoy);
  }

  Future<void> _reintentar() async {
    final asignacion = _asignacion;
    if (asignacion == null) return;
    final repo = ref.read(preoperacionalRepositoryProvider);
    await repo.reintentarFallidos();
    final deHoy = await repo.deHoy(asignacion.equipoId);
    if (!mounted) return;
    setState(() => _deHoy = deHoy);
  }

  TextEditingController _obs(String itemId) =>
      _observaciones.putIfAbsent(itemId, TextEditingController.new);

  void _calificar(ItemPlantilla item, Calificacion c) {
    setState(() {
      _calificaciones[item.id] = c;
      _error = null;
    });
  }

  Future<void> _tomarFoto(ItemPlantilla item) async {
    final captura = _captura;
    String? ruta;
    try {
      ruta = await captura.foto();
    } catch (_) {
      if (!mounted) return;
      final seguir = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('La cámara no abrió'),
          content: const Text('Puede seguir sin foto. Quedará anotado en el reporte.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Intentar otra vez')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Seguir sin foto')),
          ],
        ),
      );
      if (seguir == true && mounted) {
        setState(() {
          _sinFoto.add(item.id);
          _error = null;
        });
      }
      return;
    }
    if (ruta == null || !mounted) return;
    final anterior = _fotos[item.id];
    setState(() {
      _fotos[item.id] = ruta!;
      _sinFoto.remove(item.id);
      _error = null;
    });
    await captura.descartar(anterior);
  }

  Future<void> _firmar() async {
    final captura = _captura;
    final ruta = await captura.firma(context, titulo: 'Su firma');
    if (ruta == null || !mounted) return;
    final anterior = _firma;
    setState(() {
      _firma = ruta;
      _error = null;
    });
    await captura.descartar(anterior);
  }

  void _todoBueno(SeccionPlantilla seccion) {
    setState(() {
      for (final item in seccion.items) {
        // Respeta lo que ya marcó: "Todo bueno" llena lo que falta.
        _calificaciones.putIfAbsent(item.id, () => Calificacion.bueno);
      }
      _error = null;
    });
  }

  Future<void> _enviar() async {
    if (_enviando) return;
    final asignacion = _asignacion;
    final plantilla = _plantilla;
    if (asignacion == null || plantilla == null) return;
    final observaciones = {for (final e in _observaciones.entries) e.key: e.value.text};
    final falta = faltaParaEnviar(
      items: plantilla.items,
      calificaciones: _calificaciones,
      observaciones: observaciones,
      lecturaTexto: _lecturaCtrl.text,
      pideLectura: asignacion.unidad != 'ninguna',
      itemsConFoto: {..._fotos.keys, ..._sinFoto},
      firmado: _firma != null,
    );
    if (falta != null) {
      setState(() => _error = falta);
      return;
    }
    final concepto = calcularConcepto(plantilla.items, _calificaciones);
    if (concepto == Concepto.noApto && !await _confirmarNoApto()) return;
    setState(() {
      _error = null;
      _enviando = true;
    });
    final repo = ref.read(preoperacionalRepositoryProvider);
    await repo.enviar(
      asignacion: asignacion,
      plantilla: plantilla,
      calificaciones: Map.of(_calificaciones),
      observaciones: observaciones,
      lecturaInicial: leerLectura(_lecturaCtrl.text),
      fotos: {
        for (final e in _fotos.entries)
          if (_calificaciones[e.key] == Calificacion.malo) e.key: e.value,
      },
      sinFoto: Set.of(_sinFoto),
      firma: _firma,
    );
    _entregado = true;
    // Fotos de ítems que pasaron de M a B: no van en el reporte.
    for (final e in _fotos.entries) {
      if (_calificaciones[e.key] != Calificacion.malo) unawaited(_captura.descartar(e.value));
    }
    final deHoy = await repo.deHoy(asignacion.equipoId);
    if (!mounted) return;
    setState(() {
      _deHoy = deHoy;
      _enviando = false;
    });
    // Lo que siga subiendo por detrás: al terminar, la pantalla lo dice.
    if (deHoy?.enviado != true) await _alVolverLaRed();
  }

  Future<bool> _confirmarNoApto() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('El equipo queda NO APTO'),
        content: const Text(
            'Marcó en M un ítem crítico. Si envía así, no puede operar el equipo hoy.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Revisar')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Enviar')),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Preoperacional'),
        actions: [
          // Abierto desde el control diario, el botón ya está allá.
          if (widget.alTerminar == null && widget.pideCombustible) const BotonPedirCombustible(),
          if (widget.alTerminar == null)
            IconButton(
              onPressed: () => cerrarSesionSegura(context, ref),
              icon: const Icon(Icons.logout),
              tooltip: 'Salir',
            ),
        ],
      ),
      body: _cuerpo(),
      bottomNavigationBar: _barraEnvio(),
    );
  }

  Widget _mensaje(String texto) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(texto, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18)),
        ),
      );

  Widget _cuerpo() {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_asignacion == null) {
      return _mensaje('No tiene equipo asignado.\nHable con la administradora.');
    }
    final plantilla = _plantilla;
    if (plantilla == null) {
      return _mensaje('Este equipo no lleva preoperacional.');
    }
    final deHoy = _deHoy;
    if (deHoy != null) {
      return PreoperacionalResumenView(
        preop: deHoy,
        alSeguir: widget.alTerminar,
        textoSeguir: widget.textoSeguir,
        onReintentar: _reintentar,
      );
    }
    return _formulario(_asignacion!, plantilla);
  }

  Widget? _barraEnvio() {
    final plantilla = _plantilla;
    if (_cargando || _asignacion == null || plantilla == null || _deHoy != null) return null;
    final concepto = calcularConcepto(plantilla.items, _calificaciones);
    final faltan = plantilla.items.where((i) => !_calificaciones.containsKey(i.id)).length;
    return SafeArea(
      child: Material(
        elevation: 8,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 16)),
                ),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ConceptoChip(concepto: concepto),
                        Text(
                          faltan == 0 ? 'Todo calificado' : 'Faltan $faltan',
                          style: const TextStyle(fontSize: 15),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      // Nunca se apaga: mientras guarda, otro toque no hace nada.
                      onPressed: _enviar,
                      child: Text(_enviando ? 'Guardando…' : 'Enviar', style: const TextStyle(fontSize: 18)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _formulario(AsignacionCampo a, PlantillaPreop plantilla) {
    final secciones = plantilla.secciones;
    final encabezado = encabezadoPreop(_datos);
    final etiquetaLectura = a.unidad == 'km' ? 'Kilometraje al iniciar' : 'Horómetro al iniciar';
    // Una sola lista perezosa: la plantilla más larga tiene 60 ítems y debe
    // ir fluida en un celular de gama baja.
    final filas = <Widget Function()>[
      () => Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${plantilla.codigoFormato} · ${plantilla.titulo}',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  _Dato('Fecha', fechaColombiaLegible(DateTime.now())),
                  for (final d in encabezado) _Dato(d.etiqueta, d.valor),
                ],
              ),
            ),
          ),
      if (a.unidad != 'ninguna')
        () => Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: TextField(
                controller: _lecturaCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(fontSize: 22),
                decoration: InputDecoration(
                  labelText: etiquetaLectura,
                  helperText: a.lecturaAnterior == null
                      ? 'Escríbalo como lo ve en el equipo.'
                      : 'Es el último final. Si el equipo marca otro, corríjalo.',
                ),
                onChanged: (_) => setState(() => _error = null),
              ),
            ),
      for (final s in secciones) ...[
        () => _EncabezadoSeccion(
              seccion: s,
              completa: s.items.every((i) => _calificaciones.containsKey(i.id)),
              onTodoBueno: () => _todoBueno(s),
            ),
        for (final item in s.items)
          () => _ItemFila(
                item: item,
                calificacion: _calificaciones[item.id],
                observacion: _obs(item.id),
                foto: _fotos[item.id],
                sinFoto: _sinFoto.contains(item.id),
                onCalificar: (c) => _calificar(item, c),
                onObservacion: () => setState(() => _error = null),
                onFoto: () => _tomarFoto(item),
              ),
      ],
      () => _FirmaOperador(firma: _firma, onFirmar: _firmar),
      () => const SizedBox(height: 24),
    ];
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      itemCount: filas.length,
      itemBuilder: (context, i) => filas[i](),
    );
  }
}

class _Dato extends StatelessWidget {
  const _Dato(this.etiqueta, this.valor);

  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(etiqueta, style: const TextStyle(color: Colors.black54)),
          ),
          Expanded(child: Text(valor, style: const TextStyle(fontSize: 15))),
        ],
      ),
    );
  }
}

class _EncabezadoSeccion extends StatelessWidget {
  const _EncabezadoSeccion({
    required this.seccion,
    required this.completa,
    required this.onTodoBueno,
  });

  final SeccionPlantilla seccion;
  final bool completa;
  final VoidCallback onTodoBueno;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              seccion.nombre,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          if (completa)
            const Icon(Icons.check_circle, color: Colors.green)
          else
            OutlinedButton(onPressed: onTodoBueno, child: const Text('Todo bueno')),
        ],
      ),
    );
  }
}

class _ItemFila extends StatelessWidget {
  const _ItemFila({
    required this.item,
    required this.calificacion,
    required this.observacion,
    required this.onCalificar,
    required this.onObservacion,
    required this.onFoto,
    this.foto,
    this.sinFoto = false,
  });

  final ItemPlantilla item;
  final Calificacion? calificacion;
  final TextEditingController observacion;
  final ValueChanged<Calificacion> onCalificar;
  final VoidCallback onObservacion;
  final VoidCallback onFoto;
  final String? foto;
  final bool sinFoto;

  @override
  Widget build(BuildContext context) {
    final malo = calificacion == Calificacion.malo;
    return Card(
      color: malo ? (item.critico ? Colors.red.shade50 : Colors.orange.shade50) : null,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(children: [
                TextSpan(text: '${item.numero}. ', style: const TextStyle(fontWeight: FontWeight.bold)),
                TextSpan(text: item.texto),
                if (item.critico)
                  const TextSpan(
                    text: '  CRÍTICO',
                    style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 12),
                  ),
              ]),
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final c in Calificacion.values)
                  ChoiceChip(
                    label: Text(c.etiqueta, style: const TextStyle(fontSize: 16)),
                    selected: calificacion == c,
                    selectedColor: switch (c) {
                      Calificacion.bueno => Colors.green.shade200,
                      Calificacion.malo => Colors.red.shade200,
                      Calificacion.noAplica => Colors.grey.shade300,
                    },
                    onSelected: (_) => onCalificar(c),
                  ),
              ],
            ),
            if (malo) ...[
              TextField(
                controller: observacion,
                maxLines: 2,
                decoration: const InputDecoration(labelText: '¿Qué está mal? (obligatorio)'),
                onChanged: (_) => onObservacion(),
              ),
              const SizedBox(height: 8),
              _FotoItem(foto: foto, sinFoto: sinFoto, onFoto: onFoto),
            ],
          ],
        ),
      ),
    );
  }
}

/// Foto obligatoria de un ítem en M (HU-19).
class _FotoItem extends StatelessWidget {
  const _FotoItem({required this.foto, required this.sinFoto, required this.onFoto});

  final String? foto;
  final bool sinFoto;
  final VoidCallback onFoto;

  @override
  Widget build(BuildContext context) {
    final ruta = foto;
    if (ruta == null) {
      return Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 48,
              child: (sinFoto ? OutlinedButton.icon : FilledButton.tonalIcon)(
                onPressed: onFoto,
                icon: const Icon(Icons.photo_camera),
                label: Text(sinFoto ? 'Sin foto. Intentar otra vez' : 'Tomar foto (obligatoria)',
                    style: const TextStyle(fontSize: 16)),
              ),
            ),
          ),
        ],
      );
    }
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Image.file(
            File(ruta),
            width: 72,
            height: 72,
            fit: BoxFit.cover,
            cacheWidth: 144,
            errorBuilder: (_, _, _) => const SizedBox(width: 72, height: 72, child: Icon(Icons.image)),
          ),
        ),
        const SizedBox(width: 12),
        const Icon(Icons.check_circle, color: Colors.green),
        const SizedBox(width: 4),
        const Expanded(child: Text('Foto lista', style: TextStyle(fontSize: 16))),
        TextButton(onPressed: onFoto, child: const Text('Cambiar')),
      ],
    );
  }
}

/// Firma del operador al final del preoperacional (HU-19).
class _FirmaOperador extends StatelessWidget {
  const _FirmaOperador({required this.firma, required this.onFirmar});

  final String? firma;
  final VoidCallback onFirmar;

  @override
  Widget build(BuildContext context) {
    final ruta = firma;
    return Card(
      margin: const EdgeInsets.only(top: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Firma del operador', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            if (ruta != null)
              Container(
                height: 90,
                decoration: BoxDecoration(border: Border.all(color: Colors.black12)),
                child: Image.file(
                  File(ruta),
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Center(child: Text('Firma guardada')),
                ),
              ),
            const SizedBox(height: 8),
            BotonFirma(
              firmado: ruta != null,
              texto: 'Firmar',
              textoFirmado: 'Firmar de nuevo',
              onPressed: onFirmar,
            ),
          ],
        ),
      ),
    );
  }
}
