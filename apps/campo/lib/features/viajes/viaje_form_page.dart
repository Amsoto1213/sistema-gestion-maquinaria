import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/datos_campo/asignacion_campo.dart';
import '../../core/adjuntos/boton_firma.dart';
import '../../core/providers.dart';
import '../items/campos_extra.dart';
import '../items/campos_formulario.dart';
import 'viaje_providers.dart';
import 'viaje_repository.dart';

/// Cómo terminó el formulario.
enum SalidaViaje { enviado, borrador, descartado }

/// Formulario de un viaje (HU-15). El viaje dura horas: al cargar se guarda
/// en el celular ("Guardar y seguir") y al descargar se envía. Los dos
/// botones van fijos abajo (docs/guia-ui.md).
class ViajeFormPage extends ConsumerStatefulWidget {
  const ViajeFormPage({
    required this.asignacion,
    required this.materiales,
    this.canteras = const [],
    this.campos = const [],
    this.borrador,
    super.key,
  });

  final AsignacionCampo asignacion;
  final List<Opcion> materiales;

  /// Canteras de H&N para tocar en vez de escribir (puede escribir otra).
  final List<String> canteras;

  /// Ítems que agregó la administradora (HU-33).
  final List<CampoFormulario> campos;

  /// El viaje en curso que se retoma, si hay.
  final BorradorViaje? borrador;

  @override
  ConsumerState<ViajeFormPage> createState() => _ViajeFormPageState();
}

/// Valor de la lista de materiales que significa "Otro".
const _otro = -1;

class _ViajeFormPageState extends ConsumerState<ViajeFormPage> {
  final _otroCtrl = TextEditingController();
  final _canteraCtrl = TextEditingController();
  final _m3Ctrl = TextEditingController();
  final _puntoCargueCtrl = TextEditingController();
  final _puntoDescargueCtrl = TextEditingController();
  final _receptorCtrl = TextEditingController();
  final _obsCtrl = TextEditingController();
  final _reciboCtrl = TextEditingController();

  int? _material;
  DateTime? _cargue;
  DateTime? _descargue;
  String? _firma;
  bool _sinFirma = false;

  /// La firma de quien reporta (HU-38).
  String? _firmaPropia;
  final _fotos = <String>[];
  String? _error;
  bool _guardando = false;
  late final _respuestas = RespuestasExtra(widget.borrador?.viaje.datosExtra ?? const {});

  @override
  void initState() {
    super.initState();
    final b = widget.borrador?.viaje;
    if (b != null) {
      _material = b.materialId ?? (b.materialOtro.trim().isEmpty ? null : _otro);
      _otroCtrl.text = b.materialOtro;
      _canteraCtrl.text = b.cantera;
      _m3Ctrl.text = b.m3 > 0 ? b.m3.toString().replaceAll('.', ',').replaceFirst(RegExp(r',0$'), '') : '';
      _cargue = b.horaCargue?.toLocal();
      _descargue = b.horaDescargue?.toLocal();
      _puntoCargueCtrl.text = b.puntoCargue;
      _puntoDescargueCtrl.text = b.puntoDescargue;
      _receptorCtrl.text = b.receptorNombre;
      _obsCtrl.text = b.observaciones;
      _reciboCtrl.text = b.recibo;
      _firma = b.firma;
      _firmaPropia = b.firmaConductor;
      _fotos.addAll(b.fotos);
    }
  }

  NuevoViaje _leer() => NuevoViaje(
        materialId: _material == _otro ? null : _material,
        materialOtro: _otroCtrl.text,
        cantera: _canteraCtrl.text,
        m3: leerNumero(_m3Ctrl.text) ?? 0,
        horaCargue: _cargue,
        horaDescargue: _descargue,
        puntoCargue: _puntoCargueCtrl.text,
        puntoDescargue: _puntoDescargueCtrl.text,
        receptorNombre: _receptorCtrl.text,
        observaciones: _obsCtrl.text,
        recibo: _reciboCtrl.text,
        datosExtra: _respuestas.leer(widget.campos),
        firma: _sinFirma ? null : _firma,
        firmaConductor: _firmaPropia,
        fotos: List.of(_fotos),
      );

  @override
  void dispose() {
    for (final c in [_otroCtrl, _canteraCtrl, _m3Ctrl, _puntoCargueCtrl, _puntoDescargueCtrl, _receptorCtrl, _obsCtrl, _reciboCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Lo mínimo para guardar el cargue: qué lleva y cuánto.
  String? _validarCargue() {
    if (_material == null) return 'Elija el material.';
    if (_material == _otro && _otroCtrl.text.trim().isEmpty) return 'Escriba qué material.';
    final m3 = leerNumero(_m3Ctrl.text);
    if (m3 == null || m3 <= 0) return 'Escriba los m³ del viaje.';
    if (m3 > 60) return 'Revise los m³: $m3 es mucho para un viaje.';
    return null;
  }

  /// Mensaje del primer dato que falta para enviar, o null si se puede.
  String? _validar() {
    final cargue = _validarCargue();
    if (cargue != null) return cargue;
    if (_cargue != null && _descargue != null && _descargue!.isBefore(_cargue!)) {
      return 'El descargue no puede ser antes del cargue.';
    }
    final item = _respuestas.revisar(widget.campos);
    if (item != null) return item;
    if (_receptorCtrl.text.trim().isEmpty) return 'Escriba quién recibe.';
    if (_firma == null && !_sinFirma) return 'Falta la firma de quien recibe.';
    if (_firmaPropia == null) return 'Falta su firma.';
    return null;
  }

  Future<void> _guardar() async {
    if (_guardando) return;
    final error = _validar();
    if (error != null) {
      setState(() => _error = error);
      if (error == _respuestas.revisar(widget.campos)) _respuestas.llevarAlPendiente(widget.campos);
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    await ref.read(viajeRepositoryProvider).enviar(
          asignacion: widget.asignacion,
          viaje: _leer(),
          borrador: widget.borrador,
        );
    if (!mounted) return;
    Navigator.of(context).pop(SalidaViaje.enviado);
  }

  Future<void> _guardarBorrador() async {
    if (_guardando) return;
    final error = _validarCargue();
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() => _guardando = true);
    await ref.read(viajeRepositoryProvider).guardarBorrador(viaje: _leer(), borrador: widget.borrador);
    if (!mounted) return;
    Navigator.of(context).pop(SalidaViaje.borrador);
  }

  Future<void> _descartar() async {
    final b = widget.borrador;
    if (b == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Descartar este viaje?'),
        content: const Text('Se borra del celular y no se envía.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('No')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Descartar')),
        ],
      ),
    );
    if (ok != true) return;
    final captura = ref.read(capturaAdjuntosProvider);
    for (final r in [_firma, _firmaPropia, ..._fotos]) {
      await captura.descartar(r);
    }
    await ref.read(viajeRepositoryProvider).descartarBorrador(b);
    if (!mounted) return;
    Navigator.of(context).pop(SalidaViaje.descartado);
  }

  Future<void> _elegirHora(bool cargue) async {
    final actual = (cargue ? _cargue : _descargue) ?? DateTime.now();
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(actual));
    if (t == null) return;
    final n = DateTime.now();
    final valor = DateTime(n.year, n.month, n.day, t.hour, t.minute);
    setState(() => cargue ? _cargue = valor : _descargue = valor);
  }

  Future<void> _tomarFoto() async {
    try {
      final ruta = await ref.read(capturaAdjuntosProvider).foto();
      if (ruta != null) setState(() => _fotos.add(ruta));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('La cámara no abrió. Puede guardar sin foto.')),
      );
    }
  }

  Future<void> _quitarFoto(String ruta) async {
    setState(() => _fotos.remove(ruta));
    await ref.read(capturaAdjuntosProvider).descartar(ruta);
  }

  Future<void> _firmarPropia() async {
    final ruta = await ref.read(capturaAdjuntosProvider).firma(context, titulo: 'Su firma');
    if (ruta == null) return;
    final anterior = _firmaPropia;
    setState(() {
      _firmaPropia = ruta;
      _error = null;
    });
    await ref.read(capturaAdjuntosProvider).descartar(anterior);
  }

  Future<void> _firmar() async {
    final ruta = await ref.read(capturaAdjuntosProvider).firma(context, titulo: 'Firma de quien recibe');
    if (ruta == null) return;
    final anterior = _firma;
    setState(() {
      _firma = ruta;
      _sinFirma = false;
      _error = null;
    });
    await ref.read(capturaAdjuntosProvider).descartar(anterior);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.borrador == null ? 'Nuevo viaje' : 'Viaje en curso'),
        actions: [
          if (widget.borrador != null)
            IconButton(
              key: const Key('descartar'),
              onPressed: _descartar,
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Descartar viaje',
            ),
        ],
      ),
      body: SingleChildScrollView(
        // No es una lista perezosa: hay que poder llevar a un ítem fuera de la pantalla.
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${widget.asignacion.equipoCodigo} · ${widget.asignacion.equipoDescripcion}',
                style: const TextStyle(fontSize: 16, color: Colors.black54)),
            const SizedBox(height: 12),
            // La obra es la de la volqueta: no se elige (la pone el servidor).
            Text('Obra: ${widget.asignacion.obraNombre}', style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              key: const Key('material'),
              initialValue: _material,
              decoration: const InputDecoration(labelText: 'Material', border: OutlineInputBorder()),
              items: [
                for (final m in widget.materiales)
                  DropdownMenuItem(value: (m.id as num).toInt(), child: Text(m.nombre)),
                const DropdownMenuItem(value: _otro, child: Text('Otro')),
              ],
              onChanged: (v) => setState(() {
                _material = v;
                _error = null;
              }),
            ),
            if (_material == _otro) ...[
              const SizedBox(height: 12),
              _campo(_otroCtrl, '¿Qué material?', key: 'material-otro'),
            ],
            const SizedBox(height: 12),
            _campo(_canteraCtrl, 'Cantera (opcional)', key: 'cantera'),
            if (widget.canteras.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                key: const Key('canteras'),
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final c in widget.canteras)
                    ChoiceChip(
                      label: Text(c),
                      selected: _canteraCtrl.text.trim() == c,
                      onSelected: (_) => setState(() {
                        _canteraCtrl.text = c;
                        _error = null;
                      }),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            _campo(_reciboCtrl, 'Remisión o recibo N.º (opcional)', key: 'recibo-viaje'),
            const SizedBox(height: 12),
            _campo(_m3Ctrl, 'm³ del viaje', key: 'm3', numero: true, grande: true),
            const SizedBox(height: 16),
            _Hora(
              etiqueta: 'Hora de cargue',
              valor: _cargue,
              onAhora: () => setState(() => _cargue = DateTime.now()),
              onElegir: () => _elegirHora(true),
            ),
            _campo(_puntoCargueCtrl, 'Punto o abscisa de cargue (opcional)'),
            const SizedBox(height: 16),
            _Hora(
              etiqueta: 'Hora de descargue',
              valor: _descargue,
              onAhora: () => setState(() => _descargue = DateTime.now()),
              onElegir: () => _elegirHora(false),
            ),
            _campo(_puntoDescargueCtrl, 'Punto o abscisa de descargue (opcional)'),
            const SizedBox(height: 20),
            CamposExtra(
              campos: widget.campos,
              respuestas: _respuestas,
              onCambio: () => setState(() => _error = null),
            ),
            _campo(_receptorCtrl, 'Nombre de quien recibe', key: 'receptor'),
            const SizedBox(height: 8),
            BotonFirma(
              key: const Key('firmar'),
              firmado: _firma != null,
              texto: 'Firma de quien recibe',
              onPressed: _firmar,
            ),
            if (_firma == null)
              CheckboxListTile(
                key: const Key('sin-firma'),
                contentPadding: EdgeInsets.zero,
                value: _sinFirma,
                onChanged: (v) => setState(() {
                  _sinFirma = v ?? false;
                  _error = null;
                }),
                title: const Text('No pudo firmar'),
              ),
            const SizedBox(height: 12),
            BotonFirma(
              key: const Key('firmar-propia'),
              firmado: _firmaPropia != null,
              texto: 'Su firma',
              textoFirmado: 'Su firma está lista (cambiar)',
              onPressed: _firmarPropia,
            ),
            const SizedBox(height: 12),
            Text('Fotos (${_fotos.length} de ${ViajeRepository.maxFotos})', style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final f in _fotos)
                  Stack(
                    children: [
                      Image.file(File(f), width: 80, height: 80, fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox(width: 80, height: 80, child: Icon(Icons.photo))),
                      Positioned(
                        right: 0,
                        top: 0,
                        child: IconButton.filledTonal(
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _quitarFoto(f),
                          icon: const Icon(Icons.close, size: 16),
                          tooltip: 'Quitar',
                        ),
                      ),
                    ],
                  ),
                if (_fotos.length < ViajeRepository.maxFotos)
                  SizedBox(
                    width: 80,
                    height: 80,
                    child: OutlinedButton(
                      key: const Key('foto'),
                      onPressed: _tomarFoto,
                      child: const Icon(Icons.photo_camera),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            _campo(_obsCtrl, 'Observaciones (opcional)', lineas: 2),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // El mensaje va encima del botón, en su propia línea: no lo mueve.
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 24),
                child: Text(_error ?? '', key: const Key('error'),
                    style: const TextStyle(color: Colors.red, fontSize: 16)),
              ),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: OutlinedButton(
                        key: const Key('borrador'),
                        onPressed: _guardarBorrador,
                        child: const Text('Guardar y seguir', textAlign: TextAlign.center),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: FilledButton(
                        key: const Key('guardar'),
                        // Nunca se apaga: mientras guarda, otro toque no hace nada.
                        onPressed: _guardar,
                        child: Text(_guardando ? 'Guardando…' : 'Enviar viaje', style: const TextStyle(fontSize: 18)),
                      ),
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

  Widget _campo(TextEditingController c, String etiqueta,
      {String? key, bool numero = false, bool grande = false, int lineas = 1}) {
    return TextField(
      key: key == null ? null : Key(key),
      controller: c,
      maxLines: lineas,
      keyboardType: numero ? const TextInputType.numberWithOptions(decimal: true) : null,
      textCapitalization: numero ? TextCapitalization.none : TextCapitalization.sentences,
      style: grande ? const TextStyle(fontSize: 24) : null,
      decoration: InputDecoration(labelText: etiqueta, border: const OutlineInputBorder()),
      onChanged: (_) => setState(() => _error = null),
    );
  }
}

class _Hora extends StatelessWidget {
  const _Hora({required this.etiqueta, required this.valor, required this.onAhora, required this.onElegir});

  final String etiqueta;
  final DateTime? valor;
  final VoidCallback onAhora;
  final VoidCallback onElegir;

  @override
  Widget build(BuildContext context) {
    final v = valor;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onElegir,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  v == null ? '$etiqueta: sin marcar' : '$etiqueta: ${horaCorta(v)}',
                  style: const TextStyle(fontSize: 18),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 100,
            height: 48,
            child: FilledButton.tonal(onPressed: onAhora, child: const Text('Ahora')),
          ),
        ],
      ),
    );
  }
}

String horaCorta(DateTime t) {
  final l = t.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}
