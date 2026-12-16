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
          // Explícito: al encolar un borrador, pasa a la cola.
          estado: const Value('pendiente'),
        ));
  }

  /// Un borrador queda en el celular sin enviarse (estado 'borrador'): la
  /// cola no lo toma hasta que se vuelva a [encolar] con el mismo client_id.
  /// Lo usa el viaje de volqueta, que se empieza al cargar y se envía al
  /// descargar (HU-15).
  Future<void> guardarBorrador({
    required String clientId,
    required String tipo,
    required String payloadJson,
    required DateTime capturadoEn,
  }) {
    return _db.into(_db.colaSalida).insertOnConflictUpdate(ColaSalidaCompanion.insert(
          clientId: clientId,
          tipo: tipo,
          payload: payloadJson,
          capturadoEn: capturadoEn,
          estado: const Value('borrador'),
        ));
  }

  /// El borrador más reciente de un tipo, si hay.
  Future<ColaSalidaData?> borradorDe(String tipo) {
    return (_db.select(_db.colaSalida)
          ..where((t) => t.tipo.equals(tipo) & t.estado.equals('borrador'))
          ..orderBy([(t) => OrderingTerm.desc(t.capturadoEn)])
          ..limit(1))
        .getSingleOrNull();
  }

  /// Descarta un borrador (nunca algo ya encolado).
  Future<void> borrarBorrador(String clientId) {
    return (_db.delete(_db.colaSalida)
          ..where((t) => t.clientId.equals(clientId) & t.estado.equals('borrador')))
        .go();
  }

  /// Lo que falta por enviar: nuevos y los que fallaron (sin señal, p. ej.).
  /// Un 'error' se reintenta: si no, un envío hecho sin red no saldría nunca.
  /// Un 'fallido' no: llegó al tope y espera el botón "Reintentar".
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

  /// Cuánto dura el apartado de [reclamar] si la pasada se corta (Android
  /// mató la tarea, se cerró la app). Más que el tope de envío + aviso (45 s).
  static const duracionApartado = Duration(minutes: 2);

  /// Aparta [clientId] para enviarlo. La app y la tarea de WorkManager corren
  /// a la vez (al guardar, al volver la red) y cada una gastaría un intento:
  /// un solo UPDATE condicional, atómico en SQLite, deja pasar a una sola.
  /// No lo aparta si otra pasada lo tiene, si ya no está por enviar, o si el
  /// último rechazo fue hace menos de [esperaTrasRechazo].
  Future<bool> reclamar(
    String clientId,
    DateTime ahora, {
    Duration esperaTrasRechazo = Duration.zero,
  }) async {
    final apartadoVencido = ahora.subtract(duracionApartado);
    final rechazoViejo = ahora.subtract(esperaTrasRechazo);
    final filas = await (_db.update(_db.colaSalida)
          ..where((t) =>
              t.clientId.equals(clientId) &
              t.estado.isIn(const ['pendiente', 'error']) &
              (t.enviandoDesde.isNull() | t.enviandoDesde.isSmallerThanValue(apartadoVencido)) &
              (t.ultimoRechazoEn.isNull() |
                  t.ultimoRechazoEn.isSmallerOrEqualValue(rechazoViejo))))
        .write(ColaSalidaCompanion(enviandoDesde: Value(ahora)));
    return filas == 1;
  }

  Future<void> marcarEnviado(String clientId) {
    return (_db.update(_db.colaSalida)..where((t) => t.clientId.equals(clientId))).write(
        const ColaSalidaCompanion(estado: Value('enviado'), enviandoDesde: Value(null)));
  }

  /// Todo lo que el servidor aún no tiene, incluidos los `fallido` y los
  /// borradores: un reporte que no se pudo enviar (o un viaje a medias)
  /// sigue siendo del celular y no se borra al cerrar sesión.
  Future<List<ColaSalidaData>> sinEnviar() {
    return (_db.select(_db.colaSalida)
          ..where((t) => t.estado.isIn(const ['pendiente', 'error', 'fallido', 'borrador']))
          ..orderBy([(t) => OrderingTerm.asc(t.capturadoEn)]))
        .get();
  }

  /// Tope de intentos con error del servidor antes de pasar a `fallido`.
  static const maxIntentos = 5;

  /// [cuentaIntento] false: no hubo señal o venció la sesión; se reintenta
  /// sin gastar el tope. Con true, al llegar a [maxIntentos] el reporte pasa
  /// a `fallido`: se deja de reintentar solo, pero se conserva y se ve.
  Future<void> marcarError(
    String clientId,
    String error, {
    bool cuentaIntento = true,
    DateTime? ahora,
  }) async {
    final fila = await porClientId(clientId);
    final intentosNuevos = (fila?.intentos ?? 0) + (cuentaIntento ? 1 : 0);
    final fallido = cuentaIntento && intentosNuevos >= maxIntentos;
    await (_db.update(_db.colaSalida)..where((t) => t.clientId.equals(clientId))).write(
      ColaSalidaCompanion(
        estado: Value(fallido ? 'fallido' : 'error'),
        ultimoError: Value(error),
        intentos: Value(intentosNuevos),
        // Un rechazo nuevo es una noticia nueva: hasta que el aviso llegue al
        // servidor, la administradora no la conoce.
        avisadoEn: cuentaIntento ? const Value(null) : const Value.absent(),
        ultimoRechazoEn: cuentaIntento ? Value(ahora ?? DateTime.now()) : const Value.absent(),
        enviandoDesde: const Value(null),
      ),
    );
  }

  /// El servidor recibió el aviso del último rechazo (`envios_fallidos`).
  Future<void> marcarAvisado(String clientId, DateTime cuando) {
    return (_db.update(_db.colaSalida)..where((t) => t.clientId.equals(clientId)))
        .write(ColaSalidaCompanion(avisadoEn: Value(cuando)));
  }

  /// `fallido` cuyo aviso no llegó (sin señal en ese momento): se reintenta
  /// el aviso, no el reporte.
  Future<List<ColaSalidaData>> fallidosSinAvisar() {
    return (_db.select(_db.colaSalida)
          ..where((t) => t.estado.equals('fallido') & t.avisadoEn.isNull()))
        .get();
  }

  /// Botón "Reintentar" de la persona: los `fallido` vuelven a la cola con
  /// el contador en cero.
  Future<void> reintentarFallidos() {
    return (_db.update(_db.colaSalida)..where((t) => t.estado.equals('fallido'))).write(
      // Sin la espera tras rechazo: la persona pidió reintentar ya.
      const ColaSalidaCompanion(
        estado: Value('pendiente'),
        intentos: Value(0),
        ultimoRechazoEn: Value(null),
        enviandoDesde: Value(null),
      ),
    );
  }
}
