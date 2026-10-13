import 'package:drift/drift.dart';

/// Caché de `rpc('datos_campo')`: perfil, asignación, equipo, plantilla,
/// parámetros... todo lo que la app necesita para trabajar sin señal.
/// Una sola fila (id fijo): se reemplaza entera cada vez que hay red,
/// porque así es como se lee (ver docs/modelo-datos.md).
class CacheDatosCampo extends Table {
  IntColumn get id => integer().withDefault(const Constant(1))();
  TextColumn get json => text()();
  DateTimeColumn get generadoEn => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
