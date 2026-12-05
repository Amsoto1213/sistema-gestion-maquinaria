import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/datos_campo/asignacion_campo.dart';
import '../../core/providers.dart';
import '../control_diario/control_diario_form.dart';
import '../control_diario/fecha_colombia.dart';
import '../inicio/cerrar_sesion.dart';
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
  const PreoperacionalPage({super.key, this.alTerminar, this.textoSeguir});

  final VoidCallback? alTerminar;
  final String? textoSeguir;

  @override
  ConsumerState<PreoperacionalPage> createState() => _PreoperacionalPageState();
}

class _PreoperacionalPageState extends ConsumerState<PreoperacionalPage> {
  final _lecturaCtrl = TextEditingController();
  final _calificaciones = <String, Calificacion>{};
  final _observaciones = <String, TextEditingController>{};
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
    _cargar();
    _red = Connectivity().onConnectivityChanged.listen((estados) {
      if (estados.any((e) => e != ConnectivityResult.none)) _alVolverLaRed();
    });
  }

  @override
  void dispose() {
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
    );
    final deHoy = await repo.deHoy(asignacion.equipoId);
    if (!mounted) return;
    setState(() {
      _deHoy = deHoy;
      _enviando = false;
    });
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
                      onPressed: _enviando ? null : _enviar,
                      child: _enviando
                          ? const SizedBox(
                              width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Enviar', style: TextStyle(fontSize: 18)),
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
                onCalificar: (c) => _calificar(item, c),
                onObservacion: () => setState(() => _error = null),
              ),
      ],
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
  });

  final ItemPlantilla item;
  final Calificacion? calificacion;
  final TextEditingController observacion;
  final ValueChanged<Calificacion> onCalificar;
  final VoidCallback onObservacion;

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
            if (malo)
              TextField(
                controller: observacion,
                maxLines: 2,
                decoration: const InputDecoration(labelText: '¿Qué está mal? (obligatorio)'),
                onChanged: (_) => onObservacion(),
              ),
          ],
        ),
      ),
    );
  }
}
