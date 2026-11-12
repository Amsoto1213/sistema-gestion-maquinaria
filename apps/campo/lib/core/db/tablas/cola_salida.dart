import 'package:drift/drift.dart';

/// Cola de salida: todo lo que el celular guarda antes de poder enviarlo.
/// `client_id` es la clave: el mismo valor que lleva el reporte en el
/// servidor, para que un reenvío nunca duplique (ver CLAUDE.md, regla 1).
class ColaSalida extends Table {
  /// UUID generado en el celular. Clave primaria: un registro por reporte.
  TextColumn get clientId => text()();

  /// Qué RPC o tabla recibe este registro, p. ej. 'reporte_diario'.
  TextColumn get tipo => text()();

  /// El reporte completo, como JSON, listo para enviar tal cual.
  TextColumn get payload => text()();

  /// Hora del celular en que se guardó (va en el payload como `capturado_en`,
  /// y se repite aquí para ordenar y mostrar la cola sin decodificar el JSON).
  DateTimeColumn get capturadoEn => dateTime()();

  /// 'pendiente' | 'enviado' | 'error'.
  TextColumn get estado => text().withDefault(const Constant('pendiente'))();

  IntColumn get intentos => integer().withDefault(const Constant(0))();
  TextColumn get ultimoError => text().nullable()();

  /// Cuándo el servidor recibió el aviso de este rechazo (`envios_fallidos`):
  /// con valor, la administradora ya está enterada. Esquema v2.
  DateTimeColumn get avisadoEn => dateTime().nullable()();

  /// Último rechazo del servidor. Después de un rechazo se espera antes de
  /// reintentar: si no, cada cambio de red (datos, wifi...) gastaría un
  /// intento. Esquema v3.
  DateTimeColumn get ultimoRechazoEn => dateTime().nullable()();

  /// Una pasada de envío lo apartó (la app o la tarea de WorkManager, que
  /// corren a la vez): la otra lo salta. Vence solo si la pasada se cortó.
  /// Esquema v4.
  DateTimeColumn get enviandoDesde => dateTime().nullable()();
  DateTimeColumn get creadoEn => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {clientId};
}
