import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tablas/cache_datos_campo.dart';
import 'tablas/cola_salida.dart';

part 'app_database.g.dart';

/// Base local (SQLite vía drift). El celular escribe aquí primero;
/// la cola envía cuando hay señal (CLAUDE.md, regla 4: offline first).
@DriftDatabase(tables: [ColaSalida, CacheDatosCampo])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _abrir());

  @override
  int get schemaVersion => 1;

  static QueryExecutor _abrir() => driftDatabase(name: 'campo');
}
