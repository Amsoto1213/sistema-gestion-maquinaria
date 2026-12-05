import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'adjuntos/adjuntos_repository.dart';
import 'adjuntos/captura.dart';
import 'adjuntos/enviador_adjuntos.dart';
import 'cola/cola_salida_repository.dart';
import 'cola/enviador_cola.dart';
import 'datos_campo/datos_campo_repository.dart';
import 'db/app_database.dart';
import 'notificaciones/notificaciones.dart';
import 'supabase/auth_repository.dart';
import 'supabase/supabase_config.dart';

/// Una sola instancia de la base local durante toda la vida de la app.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final authRepositoryProvider = Provider<AuthRepository>((ref) => AuthRepository());

final colaSalidaRepositoryProvider = Provider<ColaSalidaRepository>((ref) {
  return ColaSalidaRepository(ref.watch(appDatabaseProvider));
});

final adjuntosRepositoryProvider = Provider<AdjuntosRepository>((ref) {
  return AdjuntosRepository(ref.watch(appDatabaseProvider));
});

final enviadorColaProvider = Provider<EnviadorCola>((ref) {
  return EnviadorCola.supabase(
    ref.watch(colaSalidaRepositoryProvider),
    supabase,
    notificar: notificarReporteNoEnviado,
    adjuntos: EnviadorAdjuntos.supabase(ref.watch(adjuntosRepositoryProvider), supabase),
  );
});

final datosCampoRepositoryProvider = Provider<DatosCampoRepository>((ref) {
  return DatosCampoRepository(ref.watch(appDatabaseProvider), supabase);
});

/// Cámara y firma en pantalla (HU-19).
final capturaAdjuntosProvider = Provider<CapturaAdjuntos>((ref) => const CapturaAdjuntos());
