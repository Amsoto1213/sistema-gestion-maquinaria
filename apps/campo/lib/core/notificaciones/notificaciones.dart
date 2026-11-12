import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../features/control_diario/fecha_colombia.dart';
import '../db/app_database.dart';

/// Notificaciones del celular (Android). Hoy, una sola: un reporte quedó en
/// "No se pudo enviar". Funciona también desde la tarea de WorkManager, con
/// la app cerrada: cada aislado inicializa el plugin la primera vez.
final _plugin = FlutterLocalNotificationsPlugin();
bool _iniciado = false;

bool get _hayNotificaciones => !kIsWeb && Platform.isAndroid;

const _canal = AndroidNotificationDetails(
  'reportes_no_enviados',
  'Reportes sin enviar',
  channelDescription: 'Avisa cuando un reporte no se pudo enviar.',
  importance: Importance.high,
  priority: Priority.high,
);

Future<void> _iniciar() async {
  if (_iniciado) return;
  await _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    ),
  );
  _iniciado = true;
}

/// Android 13+ exige permiso. Android mismo deja de preguntar si la persona
/// lo niega dos veces; sin permiso todo sigue igual, solo sin el aviso.
/// Nunca lanza.
Future<void> pedirPermisoNotificaciones() async {
  if (!_hayNotificaciones) return;
  try {
    await _iniciar();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (await android?.areNotificationsEnabled() ?? true) return;
    await android?.requestNotificationsPermission();
  } catch (_) {}
}

/// Texto de la notificación: frase corta, con el día del reporte.
String textoReporteNoEnviado(DateTime capturadoEn) {
  final dia = fechaColombiaLegible(capturadoEn).substring(0, 5); // dd/MM
  return 'Su reporte del $dia no se pudo enviar. Abra la app.';
}

/// Avisa que [fila] quedó en `fallido`. Tocarla abre la app. Nunca lanza.
Future<void> notificarReporteNoEnviado(ColaSalidaData fila) async {
  if (!_hayNotificaciones) return;
  try {
    await _iniciar();
    await _plugin.show(
      // Un id por reporte: si se repite, reemplaza en vez de apilar.
      id: fila.clientId.hashCode & 0x7fffffff,
      title: 'Reporte sin enviar',
      body: textoReporteNoEnviado(fila.capturadoEn),
      notificationDetails: const NotificationDetails(android: _canal),
    );
  } catch (_) {}
}
