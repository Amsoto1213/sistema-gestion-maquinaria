import 'package:drift/drift.dart';

/// Fotos y firmas guardadas en el celular hasta que el servidor confirma que
/// las tiene (HU-19). Cola aparte de la de reportes: un adjunto sube después
/// de que su reporte llegó, y el archivo se borra solo con la confirmación.
/// Esquema v5.
class AdjuntosPendientes extends Table {
  /// UUID local de la fila.
  TextColumn get id => text()();

  /// `client_id` del reporte en la cola de salida que debe llegar primero.
  TextColumn get reporteClientId => text()();

  /// Como en `adjuntos` del servidor: 'preoperacional', 'preoperacional_item'...
  TextColumn get entidad => text()();
  TextColumn get entidadClientId => text()();

  /// 'foto' | 'firma'.
  TextColumn get categoria => text()();
  IntColumn get orden => integer().withDefault(const Constant(1))();

  /// Ruta absoluta del archivo en el almacenamiento de la app.
  TextColumn get ruta => text()();
  TextColumn get mime => text()();

  /// 'pendiente' | 'fallido' (el servidor lo rechazó varias veces: el archivo
  /// se queda en el celular y no se reintenta solo).
  TextColumn get estado => text().withDefault(const Constant('pendiente'))();
  IntColumn get intentos => integer().withDefault(const Constant(0))();
  TextColumn get ultimoError => text().nullable()();

  /// Una pasada lo apartó (la app o WorkManager): la otra lo salta.
  DateTimeColumn get enviandoDesde => dateTime().nullable()();
  DateTimeColumn get creadoEn => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {entidad, entidadClientId, categoria, orden},
      ];
}
