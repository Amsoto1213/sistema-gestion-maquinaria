import 'package:campo/core/datos_campo/datos_campo_repository.dart';
import 'package:campo/core/db/app_database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late AppDatabase db;
  late DatosCampoRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    // La caché no toca el cliente: estas pruebas no llaman a la red.
    repo = DatosCampoRepository(db, SupabaseClient('http://localhost', 'x'));
  });

  tearDown(() => db.close());

  test('sin nada guardado, leerCache devuelve null', () async {
    expect(await repo.leerCache(), isNull);
  });

  test('guardar y leer devuelve los mismos datos', () async {
    final datos = {
      'perfil': {'rol': 'operador', 'usuario': 'fredy'},
      'asignacion': {'obra': {'nombre': 'Obra Prueba'}},
    };
    await repo.guardarEnCache(datos);

    expect(await repo.leerCache(), datos);
  });

  test('guardar de nuevo reemplaza la fila (una sola)', () async {
    await repo.guardarEnCache({'perfil': {'rol': 'operador'}});
    await repo.guardarEnCache({'perfil': {'rol': 'volquetero'}});

    final datos = await repo.leerCache();
    expect(DatosCampoRepository.rolDe(datos), 'volquetero');
    expect(await db.select(db.cacheDatosCampo).get(), hasLength(1));
  });

  test('avisa cuando la caché cambia', () async {
    final aviso = repo.alCambiar().first;
    await repo.guardarEnCache({'tanquea': true});
    await aviso.timeout(const Duration(seconds: 2));
  });

  test('limpiarCache deja la caché vacía', () async {
    await repo.guardarEnCache({'perfil': {'rol': 'operador'}});
    await repo.limpiarCache();

    expect(await repo.leerCache(), isNull);
  });

  test('rolDe tolera datos nulos o sin perfil', () {
    expect(DatosCampoRepository.rolDe(null), isNull);
    expect(DatosCampoRepository.rolDe({}), isNull);
    expect(DatosCampoRepository.rolDe({'perfil': null}), isNull);
  });
}
