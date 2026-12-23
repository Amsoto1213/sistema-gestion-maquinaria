import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cola/enviador_cola.dart';
import '../../core/providers.dart';
import 'app_router_gate.dart';

/// Salir de la sesión sin perder reportes: si hay reportes reales sin
/// enviar, avisa y no borra nada. Si no, borra la caché y la cola local
/// (celulares de gama baja: poco espacio) y vuelve a la puerta de inicio,
/// que mostrará el login.
///
/// Solo cuentan los tipos que tienen enviador (los reales); el registro de
/// prueba de T-04 no tiene tabla destino y no debe bloquear la salida.
Future<void> cerrarSesionSegura(BuildContext context, WidgetRef ref) async {
  final cola = ref.read(colaSalidaRepositoryProvider);
  final sinEnviar = (await cola.sinEnviar())
      .where((f) => EnviadorCola.tablaPorTipo.containsKey(f.tipo))
      .length;

  if (sinEnviar > 0) {
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hay reportes sin enviar'),
        content: Text(
          'Tiene $sinEnviar reporte(s) sin enviar. '
          'Conéctese a internet antes de salir para no perderlos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
    return;
  }

  try {
    await ref.read(authRepositoryProvider).cerrarSesion().timeout(const Duration(seconds: 5));
  } catch (_) {
    // Sin señal el servidor no se entera, pero en el celular la sesión ya se
    // borró: hay que seguir, o la pantalla se queda en la persona que salió.
  }
  await ref.read(datosCampoRepositoryProvider).limpiarCache();
  await cola.borrarTodo();
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const AppRouterGate()),
    (_) => false,
  );
}
