import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/adjuntos/boton_firma.dart';
import '../../core/providers.dart';
import '../items/campos_extra.dart';
import '../items/campos_formulario.dart';
import '../viajes/viaje_repository.dart' show leerNumero;
import 'datos_combustible.dart';
import 'tanqueo_providers.dart';
import 'tanqueo_repository.dart';

/// Formulario del tanqueo (HU-13). Guardar va fijo abajo (docs/guia-ui.md).
/// Vuelve con `true` si se guardó.
class TanqueoFormPage extends ConsumerStatefulWidget {
  const TanqueoFormPage({required this.equipo, required this.despachadoPor, this.campos = const [], this.obras = const [], super.key});

  final EquipoTanqueo equipo;
  final String despachadoPor;

  /// Ítems que agregó la administradora (HU-33).
  final List<CampoFormulario> campos;

  /// Obras para escoger cuando va a Bodega.
  final List<ObraBodega> obras;

  @override
  ConsumerState<TanqueoFormPage> createState() => _TanqueoFormPageState();
}

class _TanqueoFormPageState extends ConsumerState<TanqueoFormPage> {
  final _lectura = TextEditingController();
  final _galones = TextEditingController();
  final _valor = TextEditingController();
  final _precio = TextEditingController();
  final _ciudad = TextEditingController();
  final _recibo = TextEditingController();
  late final TextEditingController _recibe;
  Combustible _combustible = Combustible.acpm;

  final _respuestas = RespuestasExtra();
  String? _firma;
  bool _sinFirma = false;

  /// La firma de quien reporta (HU-38).
  String? _firmaPropia;

  /// El horómetro u odómetro está dañado: guarda sin lectura y el servidor
  /// lo deja "a revisar" (nunca se pierde el tanqueo, regla 3).
  bool _lecturaDanada = false;
  final _fotos = <String>[];
  String? _error;
  bool _guardando = false;

  EquipoTanqueo get _e => widget.equipo;

  /// Solo en Bodega: no hay máquina que diga la obra. Sale propuesta la suya.
  late String? _obraBodega = widget.obras.any((o) => o.id == _e.obraId) ? _e.obraId : null;

  @override
  void initState() {
    super.initState();
    _recibe = TextEditingController(text: _e.operadorNombre ?? '');
    ref.read(tanqueoRepositoryProvider).ultimoPrecio().then((p) {
      if (!mounted || p == null || _precio.text.isNotEmpty) return;
      setState(() => _precio.text = formatoGalones(p));
    });
    ref.read(tanqueoRepositoryProvider).ultimaCiudad().then((c) {
      if (!mounted || c == null || _ciudad.text.isNotEmpty) return;
      setState(() => _ciudad.text = c);
    });
  }

  @override
  void dispose() {
    for (final c in [_lectura, _galones, _valor, _precio, _ciudad, _recibo, _recibe]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Galones × precio, para mostrarlo y guardarlo si no escribe el valor.
  int? get _valorSugerido {
    final g = leerNumero(_galones.text);
    final p = leerNumero(_precio.text);
    if (g == null || g <= 0 || p == null || p <= 0 || _valor.text.trim().isNotEmpty) return null;
    return valorCalculado(g, p);
  }

  String get _etiquetaLectura => _e.unidad == 'km' ? 'Kilometraje actual' : 'Horómetro actual';

  String? _validar() {
    if (_e.esBodega && _obraBodega == null) return 'Escoja la obra.';
    final lecturaTxt = _lectura.text.trim();
    final lectura = leerNumero(lecturaTxt);
    if (!_e.esMenor && _e.pideLectura && !_lecturaDanada && lectura == null) {
      return 'Escriba el ${_etiquetaLectura.toLowerCase()}.';
    }
    if (!_lecturaDanada && lecturaTxt.isNotEmpty && lectura == null) return 'Revise el ${_etiquetaLectura.toLowerCase()}.';
    final g = leerNumero(_galones.text);
    if (g == null || g <= 0) return 'Escriba los galones.';
    if (g > 500) return 'Revise los galones: $g es mucho.';
    final precio = leerNumero(_precio.text);
    if (_precio.text.trim().isEmpty) return 'Escriba el precio del galón.';
    if (precio == null || precio <= 0) return 'Revise el precio del galón.';
    if (_ciudad.text.trim().isEmpty) return 'Escriba la ciudad del combustible.';
    if (_valor.text.trim().isNotEmpty && int.tryParse(_valor.text.replaceAll(RegExp(r'[.\s$]'), '')) == null) {
      return 'Revise el valor: solo números.';
    }
    final item = _respuestas.revisar(widget.campos);
    if (item != null) return item;
    if (_recibe.text.trim().isEmpty) return 'Escriba quién recibe.';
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
    final valor = _valor.text.replaceAll(RegExp(r'[.\s$]'), '');
    await ref.read(tanqueoRepositoryProvider).enviar(
          despachadoPor: widget.despachadoPor,
          t: NuevoTanqueo(
            equipo: _e.esBodega ? EquipoTanqueo.bodega(obraId: _obraBodega) : _e,
            lectura: _lecturaDanada ? null : leerNumero(_lectura.text),
            combustible: _combustible,
            galones: leerNumero(_galones.text)!,
            valorCop: valor.isEmpty ? null : int.parse(valor),
            precioGalon: leerNumero(_precio.text),
            ciudad: _ciudad.text,
            recibo: _recibo.text,
            datosExtra: _respuestas.leer(widget.campos),
            entregadoA: _recibe.text,
            firma: _sinFirma ? null : _firma,
            firmaEncargado: _firmaPropia,
            fotos: List.of(_fotos),
          ),
        );
    if (!mounted) return;
    Navigator.of(context).pop(true);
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

  @override
  Widget build(BuildContext context) {
    final anterior = _e.ultimaLectura;
    return Scaffold(
      appBar: AppBar(title: Text('Tanqueo · ${_e.codigo}')),
      body: SingleChildScrollView(
        // No es una lista perezosa: hay que poder llevar a un ítem fuera de la pantalla.
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_e.esBodega ? 'Combustible para guardar en una obra' : [_e.tipo, if (_e.placa != null) 'Placa ${_e.placa}'].join(' · '),
                style: const TextStyle(fontSize: 16, color: Colors.black54)),
            const SizedBox(height: 12),
            if (_e.esBodega) ...[
              DropdownButtonFormField<String>(
                key: const Key('obra-bodega'),
                initialValue: _obraBodega,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Obra', border: OutlineInputBorder()),
                items: [
                  for (final o in widget.obras)
                    DropdownMenuItem(value: o.id, child: Text(o.nombre, style: const TextStyle(fontSize: 18), overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() {
                  _obraBodega = v;
                  _error = null;
                }),
              ),
              const SizedBox(height: 16),
            ],
            if (_e.pideLectura || !_e.esMenor) ...[
              if (!_lecturaDanada)
                _campo(_lectura, _e.esMenor ? '$_etiquetaLectura (opcional)' : _etiquetaLectura,
                    key: 'lectura', numero: true, grande: true),
              if (!_e.esMenor && _e.pideLectura)
                CheckboxListTile(
                  key: const Key('lectura-danada'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _lecturaDanada,
                  title: Text(_e.unidad == 'km' ? 'El odómetro no sirve' : 'El horómetro no sirve'),
                  subtitle: _lecturaDanada ? const Text('Se guarda y la oficina lo revisa.') : null,
                  onChanged: (v) => setState(() {
                    _lecturaDanada = v ?? false;
                    _error = null;
                  }),
                ),
              if (anterior != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('Último: ${formatoGalones(anterior)}', style: const TextStyle(color: Colors.black54)),
                ),
              const SizedBox(height: 16),
            ],
            SegmentedButton<Combustible>(
              key: const Key('combustible'),
              segments: [
                for (final c in Combustible.values) ButtonSegment(value: c, label: Text(c.etiqueta, style: const TextStyle(fontSize: 18))),
              ],
              selected: {_combustible},
              onSelectionChanged: (s) => setState(() => _combustible = s.first),
            ),
            const SizedBox(height: 16),
            _campo(_galones, 'Galones', key: 'galones', numero: true, grande: true),
            const SizedBox(height: 12),
            _campo(_precio, 'Precio del galón', key: 'precio', numero: true),
            const SizedBox(height: 12),
            _campo(_ciudad, 'Ciudad del combustible', key: 'ciudad', ayuda: 'Donde tanqueó o de donde viene', maximo: 60),
            const SizedBox(height: 12),
            _campo(_valor, 'Valor total (opcional)', key: 'valor', numero: true),
            if (_valorSugerido != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Valor total: \$${formatoPesos(_valorSugerido!)} (galones × precio)',
                    key: const Key('valor-sugerido'), style: const TextStyle(color: Colors.black54)),
              ),
            const SizedBox(height: 12),
            _campo(_recibo, 'Recibo N.º (opcional)', key: 'recibo', numero: true),
            const SizedBox(height: 16),
            CamposExtra(
              campos: widget.campos,
              respuestas: _respuestas,
              onCambio: () => setState(() => _error = null),
            ),
            _campo(_recibe, 'Entregado a', key: 'recibe'),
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
            Text('Fotos (${_fotos.length} de ${TanqueoRepository.maxFotos})', style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final f in _fotos)
                  GestureDetector(
                    onLongPress: () async {
                      setState(() => _fotos.remove(f));
                      await ref.read(capturaAdjuntosProvider).descartar(f);
                    },
                    child: Image.file(File(f), width: 80, height: 80, fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox(width: 80, height: 80, child: Icon(Icons.photo))),
                  ),
                if (_fotos.length < TanqueoRepository.maxFotos)
                  SizedBox(
                    width: 80,
                    height: 80,
                    child: OutlinedButton(key: const Key('foto'), onPressed: _tomarFoto, child: const Icon(Icons.photo_camera)),
                  ),
              ],
            ),
            if (_fotos.isNotEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('Mantenga presionada una foto para quitarla.', style: TextStyle(color: Colors.black54)),
              ),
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
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 24),
                child: Text(_error ?? '', key: const Key('error'), style: const TextStyle(color: Colors.red, fontSize: 16)),
              ),
              SizedBox(
                height: 52,
                child: FilledButton(
                  key: const Key('guardar'),
                  // Nunca se apaga: mientras guarda, otro toque no hace nada.
                  onPressed: _guardar,
                  child: Text(_guardando ? 'Guardando…' : 'Guardar tanqueo', style: const TextStyle(fontSize: 18)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _campo(TextEditingController c, String etiqueta, {String? key, bool numero = false, bool grande = false, String? ayuda, int? maximo}) {
    return TextField(
      key: key == null ? null : Key(key),
      controller: c,
      keyboardType: numero ? const TextInputType.numberWithOptions(decimal: true) : null,
      textCapitalization: numero ? TextCapitalization.none : TextCapitalization.words,
      style: grande ? const TextStyle(fontSize: 24) : null,
      decoration: InputDecoration(labelText: etiqueta, helperText: ayuda, border: const OutlineInputBorder()),
      inputFormatters: [if (maximo != null) LengthLimitingTextInputFormatter(maximo)],
      onChanged: (_) => setState(() => _error = null),
    );
  }
}
