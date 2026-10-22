import 'package:drift/drift.dart';

import '../db/app_database.dart';

/// Guarda y consulta la cola de salida (SQLite local).
/// No genera el `client_id`: lo arma quien construye el payload, porque es
/// el mismo valor que viaja dentro del JSON hacia el servidor
/// (CLAUDE.md, regla 1: "Reenviar no duplica").
class ColaSalidaRepository {
  ColaSalidaRepository(this._db);

  final AppDatabase _db;

  Future<void> encolar({
    required String clientId,
    required String tipo,
    required String payloadJson,
    required DateTime capturadoEn,
  }) {
    return _db
        .into(_db.colaSalida)
        .insertOnConflictUpdate(ColaSalidaCompanion.insert(
          clientId: clientId,
          tipo: tipo,
          payload: payloadJson,
          capturadoEn: capturadoEn,
        ));
  }

  /// Lo que falta por enviar: nuevos y los que fallaron (sin señal, p. ej.).
  /// Un 'error' se reintenta: si no, un envío hecho sin red no saldría nunca.
  Future<List<ColaSalidaData>> pendientes() {
    return (_db.select(_db.colaSalida)
          ..where((t) => t.estado.isIn(const ['pendiente', 'error']))
          ..orderBy([(t) => OrderingTerm.asc(t.capturadoEn)]))
        .get();
  }

  /// Todos los registros de un tipo, el más reciente primero.
  Future<List<ColaSalidaData>> deTipo(String tipo) {
    return (_db.select(_db.colaSalida)
          ..where((t) => t.tipo.equals(tipo))
          ..orderBy([(t) => OrderingTerm.desc(t.capturadoEn)]))
        .get();
  }

  Future<ColaSalidaData?> porClientId(String clientId) {
    return (_db.select(_db.colaSalida)..where((t) => t.clientId.equals(clientId)))
        .getSingleOrNull();
  }

  /// Al cerrar sesión sin reportes pendientes: no dejar nada de otra persona.
  Future<void> borrarTodo() => _db.delete(_db.colaSalida).go();

  Future<void> marcarEnviado(String clientId) {
    return (_db.update(_db.colaSalida)..where((t) => t.clientId.equals(clientId)))
        .write(const ColaSalidaCompanion(estado: Value('enviado')));
  }

  Future<void> marcarError(String clientId, String error) async {
    final fila = await porClientId(clientId);
    final intentosNuevos = (fila?.intentos ?? 0) + 1;
    await (_db.update(_db.colaSalida)..where((t) => t.clientId.equals(clientId))).write(
      ColaSalidaCompanion(
        estado: const Value('error'),
        ultimoError: Value(error),
        intentos: Value(intentosNuevos),
      ),
    );
  }
}
