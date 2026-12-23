import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/adjuntos/captura.dart';
import '../../core/datos_campo/asignacion_campo.dart';
import '../../core/providers.dart';
import 'novedades_repository.dart';

/// Reportar un daño u otro inconveniente (HU-41). Devuelve true si salió, false
/// si quedó guardada en el celular y null si la persona se devolvió.
class ReportarNovedadPage extends ConsumerStatefulWidget {
  const ReportarNovedadPage({super.key, required this.asignacion});

  final AsignacionCampo asignacion;

  @override
  ConsumerState<ReportarNovedadPage> createState() => _ReportarNovedadPageState();
}

class _ReportarNovedadPageState extends ConsumerState<ReportarNovedadPage> {
  final _que = TextEditingController();
  final _fotos = <String>[];
  late final CapturaAdjuntos _captura = ref.read(capturaAdjuntosProvider);
  TipoNovedad? _tipo;
  String? _error;
  bool _guardando = false;

  @override
  void dispose() {
    // Se devolvió sin enviar: las fotos no van a ninguna novedad.
    if (!_guardando) {
      for (final f in _fotos) {
        _captura.descartar(f);
      }
    }
    _que.dispose();
    super.dispose();
  }

  Future<void> _tomarFoto() async {
    try {
      final ruta = await _captura.foto();
      if (ruta == null) return;
      if (!mounted) {
        await _captura.descartar(ruta);
        return;
      }
      setState(() => _fotos.add(ruta));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('La cámara no abrió. Puede enviar sin foto.')),
      );
    }
  }

  Future<void> _enviar() async {
    if (_guardando) return;
    final error = _tipo == null
        ? 'Escoja qué pasó.'
        : _que.text.trim().length < 5
            ? 'Escriba qué pasó.'
            : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    final enviada = await ref.read(novedadesRepositoryProvider).reportar(
          asignacion: widget.asignacion,
          que: _tipo!,
          descripcion: _que.text,
          fotos: List.of(_fotos),
        );
    if (mounted) Navigator.of(context).pop(enviada);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reportar novedad')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Equipo ${widget.asignacion.equipoCodigo} · ${widget.asignacion.obraNombre}',
                style: const TextStyle(fontSize: 16, color: Colors.black54)),
            const SizedBox(height: 12),
            const Text('¿Qué pasó?', style: TextStyle(fontSize: 18)),
            const SizedBox(height: 8),
            for (final t in TipoNovedad.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ChoiceChip(
                  key: Key('tipo-${t.valor}'),
                  label: SizedBox(width: double.infinity, child: Text(t.etiqueta, style: const TextStyle(fontSize: 18))),
                  padding: const EdgeInsets.all(12),
                  selected: _tipo == t,
                  onSelected: (_) => setState(() {
                    _tipo = t;
                    _error = null;
                  }),
                ),
              ),
            if (_tipo == TipoNovedad.dano)
              Container(
                key: const Key('aviso-peligro'),
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(8)),
                child: Text('Si hay peligro, pare la máquina y llame a la administradora.',
                    style: TextStyle(fontSize: 16, color: Colors.red.shade900, fontWeight: FontWeight.w600)),
              ),
            const SizedBox(height: 4),
            TextField(
              key: const Key('que-paso'),
              controller: _que,
              minLines: 3,
              maxLines: 6,
              maxLength: 500,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontSize: 18),
              decoration: const InputDecoration(
                labelText: 'Cuente qué pasó',
                hintText: 'Ej.: se rompió una manguera del brazo',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 8),
            Text('Fotos, si puede (${_fotos.length} de ${NovedadesRepository.maxFotos})', style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final f in _fotos)
                  GestureDetector(
                    onLongPress: () {
                      setState(() => _fotos.remove(f));
                      _captura.descartar(f);
                    },
                    child: Image.file(File(f), width: 80, height: 80, fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox(width: 80, height: 80, child: Icon(Icons.photo))),
                  ),
                if (_fotos.length < NovedadesRepository.maxFotos)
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
          padding: EdgeInsets.fromLTRB(16, 8, 16, 12 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_error!, style: TextStyle(fontSize: 16, color: Theme.of(context).colorScheme.error)),
                ),
              SizedBox(
                height: 56,
                width: double.infinity,
                child: FilledButton(
                  key: const Key('enviar-novedad'),
                  onPressed: _enviar,
                  child: Text(_guardando ? 'Guardando…' : 'Enviar', style: const TextStyle(fontSize: 18)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
