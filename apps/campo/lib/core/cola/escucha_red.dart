import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';

/// Con la app abierta, en cualquier pantalla: al volver la red, vacía la cola.
final escuchaRedProvider = Provider<void>((ref) {
  final suscripcion = Connectivity().onConnectivityChanged.listen((estados) async {
    if (estados.every((e) => e == ConnectivityResult.none)) return;
    try {
      await ref.read(enviadorColaProvider).vaciar();
    } catch (_) {
      // El reporte sigue en la cola; se reintenta en la próxima ocasión.
    }
  });
  ref.onDispose(suscripcion.cancel);
});
