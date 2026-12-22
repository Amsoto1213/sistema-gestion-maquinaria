import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/datos_campo/asignacion_campo.dart';
import '../../core/providers.dart';
import '../control_diario/fecha_colombia.dart';
import '../inicio/cerrar_sesion.dart';
import '../items/campos_formulario.dart';
import '../preoperacional/encabezado_preop.dart';
import '../preoperacional/plantilla_preop.dart';
import '../preoperacional/preoperacional_page.dart';
import '../preoperacional/preoperacional_providers.dart';
import '../preoperacional/preoperacional_repository.dart';
import '../preoperacional/preoperacional_resumen_view.dart';
import '../solicitud_combustible/boton_pedir_combustible.dart';
import 'viaje_form_page.dart';
import 'viaje_providers.dart';
import 'viaje_repository.dart';

/// Inicio del conductor de volqueta (HU-15): preoperacional del día, viajes
/// de hoy con sus totales y "Nuevo viaje" fijo abajo. Todo sale de la base
/// local: funciona sin señal.
class InicioConductorPage extends ConsumerStatefulWidget {
  const InicioConductorPage({super.key});

  @override
  ConsumerState<InicioConductorPage> createState() => _InicioConductorPageState();
}

class _InicioConductorPageState extends ConsumerState<InicioConductorPage> {
  StreamSubscription<List<ConnectivityResult>>? _red;
  bool _cargando = true;
  Map<String, dynamic>? _datos;
  AsignacionCampo? _asignacion;
  PreoperacionalDeHoy? _preop;
  bool _llevaPreop = false;
  bool _exigePreop = false;
  List<ViajeDeHoy> _viajes = const [];
  BorradorViaje? _borrador;

  List<Opcion> get _materiales => Opcion.lista(_datos, 'materiales');

  @override
  void initState() {
    super.initState();
    _cargar(conRed: true);
    _red = Connectivity().onConnectivityChanged.listen((estados) {
      if (estados.any((e) => e != ConnectivityResult.none)) _alVolverLaRed();
    });
  }

  @override
  void dispose() {
    _red?.cancel();
    super.dispose();
  }

  Future<void> _alVolverLaRed() async {
    await ref.read(viajeRepositoryProvider).intentarEnviar();
    await _cargar();
  }

  Future<void> _cargar({bool conRed = false}) async {
    if (conRed) await ref.read(viajeRepositoryProvider).intentarEnviar();
    final repoDatos = ref.read(datosCampoRepositoryProvider);
    final datos = conRed ? await repoDatos.obtener() : await repoDatos.leerCache();
    final asignacion = AsignacionCampo.desde(datos);
    final preop = asignacion == null
        ? null
        : await ref.read(preoperacionalRepositoryProvider).deHoy(asignacion.equipoId);
    final viajes = await ref.read(viajeRepositoryProvider).deHoy(materiales: Opcion.lista(datos, 'materiales'));
    final borrador = await ref.read(viajeRepositoryProvider).borrador();
    if (!mounted) return;
    setState(() {
      _datos = datos;
      _asignacion = asignacion;
      _preop = preop;
      _llevaPreop = PlantillaPreop.desde(datos) != null;
      _exigePreop = exigePreoperacional(datos);
      _viajes = viajes;
      _borrador = borrador;
      _cargando = false;
    });
  }

  Future<void> _abrirPreoperacional() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (context) => PreoperacionalPage(
        alTerminar: () => Navigator.of(context).pop(),
        textoSeguir: 'Ir a los viajes',
      ),
    ));
    await _cargar();
  }

  /// Con `exigir_preoperacional`, sin el del día no se registran viajes.
  bool get _bloqueadoPorPreop => _llevaPreop && _exigePreop && _preop == null;

  Future<void> _nuevoViaje() async {
    final a = _asignacion;
    if (a == null) return;
    final salida = await Navigator.of(context).push<SalidaViaje>(MaterialPageRoute(
      builder: (_) => ViajeFormPage(
        asignacion: a,
        materiales: _materiales,
        canteras: canterasDe(_datos),
        campos: CampoFormulario.de(_datos, CampoFormulario.viaje, a.equipoTipo, equipoId: a.equipoId),
        borrador: _borrador,
      ),
    ));
    await _cargar();
    if (!mounted || salida == null) return;
    final ultimo = _viajes.isEmpty ? null : _viajes.first;
    final texto = switch (salida) {
      SalidaViaje.enviado =>
        ultimo?.enviado == true ? 'Viaje enviado.' : 'Viaje guardado. Se está enviando; sin señal, sale solo.',
      SalidaViaje.borrador => 'Viaje guardado en el celular. Termínelo al descargar.',
      SalidaViaje.descartado => 'Viaje descartado.',
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
    // Lo que siga subiendo por detrás: al terminar, la lista lo dice.
    if (salida == SalidaViaje.enviado && ultimo?.enviado != true) await _alVolverLaRed();
  }

  @override
  Widget build(BuildContext context) {
    final puedeViaje = !_cargando && _asignacion != null && !_bloqueadoPorPreop;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Viajes'),
        actions: [
          const BotonPedirCombustible(),
          IconButton(
            onPressed: () => cerrarSesionSegura(context, ref),
            icon: const Icon(Icons.logout),
            tooltip: 'Salir',
          ),
        ],
      ),
      body: _cuerpo(),
      // Fijo abajo, siempre en el mismo lugar (docs/guia-ui.md §1).
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: SizedBox(
            height: 56,
            child: FilledButton.icon(
              key: const Key('nuevo-viaje'),
              onPressed: puedeViaje ? _nuevoViaje : null,
              icon: Icon(_borrador == null ? Icons.add : Icons.flag),
              label: Text(_borrador == null ? 'Nuevo viaje' : 'Terminar viaje', style: const TextStyle(fontSize: 18)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cuerpo() {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    final a = _asignacion;
    if (a == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No tiene vehículo asignado.\nHable con la administradora.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 18)),
        ),
      );
    }
    final total = totalDelDia(_viajes);
    final preop = _preop;
    return RefreshIndicator(
      onRefresh: () => _cargar(conRed: true),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('${a.equipoCodigo} · ${fechaColombiaLegible(DateTime.now())}',
              style: const TextStyle(fontSize: 16, color: Colors.black54)),
          const SizedBox(height: 8),
          if (_llevaPreop)
            Card(
              child: ListTile(
                key: const Key('preoperacional'),
                leading: preop == null
                    ? const Icon(Icons.assignment_late, color: Colors.orange)
                    : ConceptoChip(concepto: preop.concepto),
                title: Text(preop == null ? 'Hacer el preoperacional' : 'Preoperacional de hoy'),
                subtitle: Text(preop == null
                    ? (_exigePreop ? 'Hágalo antes de registrar viajes.' : 'Hágalo antes de salir.')
                    : instruccionPreop(preop)),
                trailing: const Icon(Icons.chevron_right),
                onTap: _abrirPreoperacional,
              ),
            ),
          if (_borrador != null)
            Card(
              color: Colors.amber.shade50,
              child: ListTile(
                key: const Key('viaje-en-curso'),
                leading: const Icon(Icons.local_shipping, size: 32),
                title: const Text('Viaje en curso'),
                subtitle: Text(_textoBorrador(_borrador!)),
                trailing: const Icon(Icons.chevron_right),
                onTap: _bloqueadoPorPreop ? null : _nuevoViaje,
              ),
            ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(child: _Total(valor: '${total.viajes}', etiqueta: total.viajes == 1 ? 'viaje hoy' : 'viajes hoy')),
                  Expanded(child: _Total(valor: formatoM3(total.m3), etiqueta: 'm³ hoy')),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (_viajes.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Aún no hay viajes hoy.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16)),
            ),
          for (final v in _viajes)
            ListTile(
              leading: Icon(
                v.enviado ? Icons.cloud_done : (v.fallido ? Icons.error : Icons.cloud_upload),
                color: v.enviado ? Colors.green : (v.fallido ? Colors.red : Colors.orange),
              ),
              title: Text('${v.material} · ${formatoM3(v.m3)} m³'),
              subtitle: Text('${horaCorta(v.capturadoEn)} · ${v.enviado ? 'Enviado' : (v.fallido ? 'No se pudo enviar' : 'Sin enviar (espera señal)')}'),
            ),
          if (_viajes.any((v) => v.fallido))
            TextButton(
              onPressed: () async {
                await ref.read(viajeRepositoryProvider).reintentarFallidos();
                await _cargar();
              },
              child: const Text('Reintentar los que no se enviaron'),
            ),
        ],
      ),
    );
  }
}

extension on _InicioConductorPageState {
  String _textoBorrador(BorradorViaje b) {
    final v = b.viaje;
    final material = v.materialId == null
        ? (v.materialOtro.trim().isEmpty ? 'Material' : v.materialOtro.trim())
        : _materiales.where((m) => m.id == v.materialId).map((m) => m.nombre).firstOrNull ?? 'Material';
    final cargue = v.horaCargue == null ? '' : ' · cargó ${horaCorta(v.horaCargue!)}';
    return '$material · ${formatoM3(v.m3)} m³$cargue';
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.valor, required this.etiqueta});
  final String valor;
  final String etiqueta;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text(valor, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold)),
          Text(etiqueta, style: const TextStyle(fontSize: 16)),
        ],
      );
}

/// "7,5" o "12": sin ceros de más, con coma decimal.
String formatoM3(double v) {
  final s = v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
  return s.replaceAll('.', ',');
}
