import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'firma_obra_providers.dart';
import 'firma_obra_repository.dart';

/// El representante de la obra ve qué firma, escribe quién es y firma con el
/// dedo. Devuelve la [FirmaRepresentante], o null si se devolvió.
class FirmaRepresentantePage extends ConsumerStatefulWidget {
  const FirmaRepresentantePage({super.key, required this.resumen});

  /// Una línea por control: qué está firmando.
  final List<String> resumen;

  @override
  ConsumerState<FirmaRepresentantePage> createState() => _FirmaRepresentantePageState();
}

class _FirmaRepresentantePageState extends ConsumerState<FirmaRepresentantePage> {
  final _nombre = TextEditingController();
  final _cedula = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _recordar();
  }

  Future<void> _recordar() async {
    final u = await ref.read(firmaObraRepositoryProvider).ultimoRepresentante();
    if (!mounted || u == null || _nombre.text.isNotEmpty) return;
    _nombre.text = u.nombre;
    _cedula.text = u.cedula;
  }

  @override
  void dispose() {
    _nombre.dispose();
    _cedula.dispose();
    super.dispose();
  }

  Future<void> _firmar() async {
    final nombre = _nombre.text.trim();
    if (nombre.length < 3) {
      setState(() => _error = 'Escriba el nombre de quien firma.');
      return;
    }
    if (_cedula.text.trim().isEmpty) {
      setState(() => _error = 'Escriba la cédula de quien firma.');
      return;
    }
    final ruta = await ref.read(capturaAdjuntosProvider).firma(context, titulo: 'Firma del representante');
    if (ruta == null || !mounted) return;
    Navigator.of(context).pop(FirmaRepresentante(nombre: nombre, cedula: _cedula.text.trim(), ruta: ruta));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Firma de la obra')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Va a firmar', style: TextStyle(color: Colors.black54)),
                  for (final r in widget.resumen)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(r, style: const TextStyle(fontSize: 18)),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('representante-nombre'),
            controller: _nombre,
            maxLength: 120,
            textCapitalization: TextCapitalization.words,
            style: const TextStyle(fontSize: 20),
            decoration: const InputDecoration(labelText: 'Nombre del representante', counterText: ''),
            onChanged: (_) => setState(() => _error = null),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('representante-cedula'),
            controller: _cedula,
            maxLength: 30,
            keyboardType: TextInputType.number,
            style: const TextStyle(fontSize: 20),
            decoration: const InputDecoration(labelText: 'Cédula', counterText: ''),
            onChanged: (_) => setState(() => _error = null),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_error!, key: const Key('error-representante'), style: const TextStyle(color: Colors.red, fontSize: 16)),
                ),
              SizedBox(
                height: 52,
                child: FilledButton.icon(
                  key: const Key('firmar-representante'),
                  onPressed: _firmar,
                  icon: const Icon(Icons.draw),
                  label: const Text('Firmar', style: TextStyle(fontSize: 18)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
