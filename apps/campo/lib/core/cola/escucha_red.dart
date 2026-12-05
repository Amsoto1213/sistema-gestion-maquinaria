import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import 'enviador_cola.dart';
import 'segundo_plano.dart';

/// Esperas tras el aviso de red. Android avisa que volvió la red antes de que
/// la conexión sirva (al quitar el modo avión, por ejemplo): esa primera pasada
/// falla como "sin señal" y, sin otra, el reporte esperaba a la tarea de 15 min.
const esperasTrasVolverLaRed = [Duration.zero, Duration(seconds: 10), Duration(seconds: 30)];

/// Vacía la cola y, si quedó algo por falta de conexión, lo vuelve a intentar
/// tras cada espera. Para en la primera pasada completa.
@visibleForTesting
Future<void> vaciarAlVolverLaRed(
  Future<ResultadoVaciado> Function() vaciar, {
  List<Duration> esperas = esperasTrasVolverLaRed,
  Future<void> Function(Duration) dormir = Future<void>.delayed,
}) async {
  for (final espera in esperas) {
    if (espera > Duration.zero) await dormir(espera);
    try {
      if ((await vaciar()).completo) return;
    } catch (_) {
      // El reporte sigue en la cola; se reintenta en la próxima espera.
    }
  }
}

/// Con la app abierta, en cualquier pantalla: al volver la red, vacía la cola.
final escuchaRedProvider = Provider<void>((ref) {
  final suscripcion = Connectivity().onConnectivityChanged.listen((estados) async {
    if (estados.every((e) => e == ConnectivityResult.none)) return;
    // WorkManager espera a que la red de verdad sirva y reintenta con espera:
    // cubre el caso aunque la app se cierre enseguida.
    await programarEnvioEnSegundoPlano();
    await vaciarAlVolverLaRed(() => ref.read(enviadorColaProvider).vaciar());
  });
  ref.onDispose(suscripcion.cancel);
});
