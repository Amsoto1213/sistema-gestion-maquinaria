import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/db/app_database.dart';
import '../../core/providers.dart';

/// Pantalla de prueba de T-04: valida que la cola de salida guarda un
/// registro en modo avión y que sigue ahí al reabrir la app. No habla con
/// ninguna tabla real a propósito (tipo 'prueba_t04', sin enviador) para no
/// generar ruido en reportes_diarios con datos falsos. Se quita en HU-11,
/// cuando el control diario real reemplaza esta pantalla.
class InicioPage extends ConsumerStatefulWidget {
  const InicioPage({super.key});

  @override
  ConsumerState<InicioPage> createState() => _InicioPageState();
}

class _InicioPageState extends ConsumerState<InicioPage> {
  static const _uuid = Uuid();
  List<ColaSalidaData> _pendientes = const [];
  bool _cargando = false;

  @override
  void initState() {
    super.initState();
    _refrescar();
  }

  Future<void> _refrescar() async {
    final filas = await ref.read(colaSalidaRepositoryProvider).pendientes();
    if (!mounted) return;
    setState(() => _pendientes = filas);
  }

  Future<void> _guardarRegistroDePrueba() async {
    final ahora = DateTime.now();
    final clientId = _uuid.v4();
    final payload = jsonEncode({
      'client_id': clientId,
      'capturado_en': ahora.toIso8601String(),
      'nota': 'Registro de prueba (T-04)',
    });
    await ref.read(colaSalidaRepositoryProvider).encolar(
          clientId: clientId,
          tipo: 'prueba_t04',
          payloadJson: payload,
          capturadoEn: ahora,
        );
    await _refrescar();
  }

  Future<void> _cerrarSesion() async {
    await ref.read(authRepositoryProvider).cerrarSesion();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Prueba de cola (T-04)'),
        actions: [
          IconButton(onPressed: _cerrarSesion, icon: const Icon(Icons.logout)),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton.icon(
              onPressed: _cargando
                  ? null
                  : () async {
                      setState(() => _cargando = true);
                      await _guardarRegistroDePrueba();
                      if (mounted) setState(() => _cargando = false);
                    },
              icon: const Icon(Icons.save_outlined),
              label: const Text('Guardar registro de prueba'),
            ),
          ),
          Expanded(
            child: _pendientes.isEmpty
                ? const Center(child: Text('Sin registros en la cola'))
                : ListView.builder(
                    itemCount: _pendientes.length,
                    itemBuilder: (context, i) {
                      final fila = _pendientes[i];
                      return ListTile(
                        leading: const Icon(Icons.pending_outlined),
                        title: Text(fila.clientId),
                        subtitle: Text('${fila.tipo} · ${fila.capturadoEn}'),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
