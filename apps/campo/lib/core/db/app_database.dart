import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tablas/adjuntos_pendientes.dart';
import 'tablas/cache_datos_campo.dart';
import 'tablas/cola_salida.dart';

part 'app_database.g.dart';

/// Base local (SQLite vía drift). El celular escribe aquí primero;
/// la cola envía cuando hay señal (CLAUDE.md, regla 4: offline first).
@DriftDatabase(tables: [ColaSalida, CacheDatosCampo, AdjuntosPendientes])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _abrir());

  @override
  int get schemaVersion => 5;

  /// `shareAcrossIsolates` no cubre motores de Flutter independientes, y la
  /// tarea de WorkManager puede correr en uno aparte: si dos conexiones
  /// coinciden, SQLite espera en vez de fallar con "database is locked".
  ///
  /// Las actualizaciones del APK conservan la cola: cada versión nueva del
  /// esquema solo agrega, nunca borra (un reporte sin enviar no se pierde).
  @override
  MigrationStrategy get migration => MigrationStrategy(
        onUpgrade: (m, desde, hasta) async {
          if (desde < 2) await m.addColumn(colaSalida, colaSalida.avisadoEn);
          if (desde < 3) await m.addColumn(colaSalida, colaSalida.ultimoRechazoEn);
          if (desde < 4) await m.addColumn(colaSalida, colaSalida.enviandoDesde);
          if (desde < 5) await m.createTable(adjuntosPendientes);
        },
        beforeOpen: (_) => customStatement('PRAGMA busy_timeout = 5000'),
      );

  /// `shareAcrossIsolates`: dentro de un mismo motor, drift ordena los accesos
  /// de la app y de la tarea de WorkManager.
  static QueryExecutor _abrir() => driftDatabase(
        name: 'campo',
        native: const DriftNativeOptions(shareAcrossIsolates: true),
      );
}
