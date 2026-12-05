import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';

import '../adjuntos/adjuntos_repository.dart';
import '../adjuntos/enviador_adjuntos.dart';
import '../db/app_database.dart';
import '../notificaciones/notificaciones.dart';
import '../supabase/supabase_config.dart';
import 'cola_salida_repository.dart';
import 'enviador_cola.dart';

/// Envío de la cola con la app cerrada (HU-18), con WorkManager de Android.
///
/// Dos tareas con el mismo trabajo (vaciar la cola):
/// - una **única** que Android lanza apenas hay red; se programa cada vez que
///   se guarda un reporte;
/// - una **periódica** (cada 15 min, el mínimo de Android) como red de
///   seguridad por si la otra no llegó a correr.
const tareaVaciarCola = 'vaciar_cola';
const _nombreUnica = 'hyn.vaciar_cola';
const _nombrePeriodica = 'hyn.vaciar_cola.periodica';

bool get _hayWorkManager => !kIsWeb && Platform.isAndroid;

/// Se llama una vez en `main()`.
Future<void> iniciarSegundoPlano() async {
  if (!_hayWorkManager) return;
  await Workmanager().initialize(callbackDispatcher);
  await Workmanager().registerPeriodicTask(
    _nombrePeriodica,
    tareaVaciarCola,
    frequency: const Duration(minutes: 15),
    constraints: Constraints(networkType: NetworkType.connected),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
  );
}

/// Pide a Android que vacíe la cola apenas haya red, aunque la app se cierre.
/// Nunca lanza: guardar el reporte ya funcionó y no debe fallar por esto.
Future<void> programarEnvioEnSegundoPlano() async {
  if (!_hayWorkManager) return;
  try {
    await Workmanager().registerOneOffTask(
      _nombreUnica,
      tareaVaciarCola,
      constraints: Constraints(networkType: NetworkType.connected),
      // `update` deja una nueva detrás de la que esté corriendo: con `keep`
      // el reporte recién guardado podía quedar sin tarea que lo envíe.
      existingWorkPolicy: ExistingWorkPolicy.update,
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(seconds: 30),
    );
  } catch (_) {}
}

/// Punto de entrada que Android invoca con la app cerrada, en un aislado
/// aparte de la interfaz. Tiene que ser una función de nivel superior.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((tarea, datos) async {
    try {
      return await ejecutarTareaDeFondo();
    } catch (_) {
      return false; // Android reintenta con espera
    }
  });
}

/// Lo que hace la tarea. `true`: terminó (aunque algún reporte pase a
/// `fallido`); `false`: quedaron reportes por falta de señal o de sesión.
///
/// Este aislado no comparte nada con la app: levanta su propio cliente de
/// Supabase (la sesión sale del almacenamiento del celular) y abre la base
/// local compartida (`shareAcrossIsolates`).
@visibleForTesting
Future<bool> ejecutarTareaDeFondo() async {
  DartPluginRegistrant.ensureInitialized();
  // Si la tarea corre dentro de la app abierta, esto ya estaba hecho y se salta.
  await inicializarSupabase();

  final db = AppDatabase();
  try {
    final cola = ColaSalidaRepository(db);
    final adjuntos = AdjuntosRepository(db);
    if ((await cola.pendientes()).isEmpty && (await adjuntos.listosParaSubir()).isEmpty) return true;

    if (supabase.auth.currentSession == null) {
      // Sin sesión no hay a quién atribuirle el reporte. La cola espera el
      // próximo inicio de sesión; reintentar aquí no la arregla.
      return true;
    }
    if (!await _sesionVigente()) return false;

    final resultado = await EnviadorCola.supabase(
      cola,
      supabase,
      notificar: notificarReporteNoEnviado,
      adjuntos: EnviadorAdjuntos.supabase(adjuntos, supabase),
    ).vaciar();
    return resultado.completo;
  } finally {
    await db.close();
  }
}

/// Renueva la sesión si el token ya venció (la app cerrada no lo renueva sola).
Future<bool> _sesionVigente() async {
  final sesion = supabase.auth.currentSession;
  if (sesion == null) return false;
  if (!sesion.isExpired) return true;
  try {
    await supabase.auth.refreshSession();
    return true;
  } catch (_) {
    // Sin señal o sin sesión renovable: se reintenta luego. El reporte queda.
    return false;
  }
}
