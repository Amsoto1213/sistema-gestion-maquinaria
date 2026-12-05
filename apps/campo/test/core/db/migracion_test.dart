import 'package:campo/core/adjuntos/adjuntos_repository.dart';
import 'package:campo/core/cola/cola_salida_repository.dart';
import 'package:campo/core/db/app_database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Un celular con la versión anterior de la app (esquema v1) y reportes sin
/// enviar se actualiza con el APK nuevo: la cola no se pierde.
void main() {
  test('de v1 a la actual: agrega columnas y conserva la cola', () async {
    final db = AppDatabase(NativeDatabase.memory(setup: (raw) {
      raw.execute('''
        CREATE TABLE cola_salida (
          client_id TEXT NOT NULL, tipo TEXT NOT NULL, payload TEXT NOT NULL,
          capturado_en INTEGER NOT NULL, estado TEXT NOT NULL DEFAULT 'pendiente',
          intentos INTEGER NOT NULL DEFAULT 0, ultimo_error TEXT,
          creado_en INTEGER NOT NULL DEFAULT (CAST(strftime('%s', CURRENT_TIMESTAMP) AS INTEGER)),
          PRIMARY KEY (client_id));
        CREATE TABLE cache_datos_campo (
          id INTEGER NOT NULL DEFAULT 1, json TEXT NOT NULL, generado_en INTEGER NOT NULL,
          PRIMARY KEY (id));
        INSERT INTO cola_salida (client_id, tipo, payload, capturado_en, estado, intentos)
        VALUES ('sin-enviar', 'reporte_diario', '{"client_id":"sin-enviar"}', 1793700000, 'error', 2);
        PRAGMA user_version = 1;
      ''');
    }));
    addTearDown(db.close);
    final cola = ColaSalidaRepository(db);

    final fila = await cola.porClientId('sin-enviar');

    expect(fila!.estado, 'error');
    expect(fila.intentos, 2);
    expect(fila.avisadoEn, isNull);
    expect(fila.ultimoRechazoEn, isNull);
    expect(fila.enviandoDesde, isNull);
    expect((await cola.pendientes()).map((f) => f.clientId), ['sin-enviar']);
  });

  test('de v3 a v4 (APK 0.2.1+4): conserva cola y la espera tras rechazo', () async {
    final db = AppDatabase(NativeDatabase.memory(setup: (raw) {
      raw.execute('''
        CREATE TABLE cola_salida (
          client_id TEXT NOT NULL, tipo TEXT NOT NULL, payload TEXT NOT NULL,
          capturado_en INTEGER NOT NULL, estado TEXT NOT NULL DEFAULT 'pendiente',
          intentos INTEGER NOT NULL DEFAULT 0, ultimo_error TEXT,
          creado_en INTEGER NOT NULL DEFAULT (CAST(strftime('%s', CURRENT_TIMESTAMP) AS INTEGER)),
          avisado_en INTEGER NULL, ultimo_rechazo_en INTEGER NULL,
          PRIMARY KEY (client_id));
        CREATE TABLE cache_datos_campo (
          id INTEGER NOT NULL DEFAULT 1, json TEXT NOT NULL, generado_en INTEGER NOT NULL,
          PRIMARY KEY (id));
        INSERT INTO cola_salida (client_id, tipo, payload, capturado_en, estado, intentos, ultimo_rechazo_en)
        VALUES ('rechazado', 'reporte_diario', '{"client_id":"rechazado"}', 1793700000, 'error', 2, 1793700100);
        PRAGMA user_version = 3;
      ''');
    }));
    addTearDown(db.close);
    final cola = ColaSalidaRepository(db);

    final fila = await cola.porClientId('rechazado');

    expect(fila!.intentos, 2);
    expect(fila.ultimoRechazoEn, isNotNull);
    expect(fila.enviandoDesde, isNull);
    expect(
        await cola.reclamar('rechazado', fila.ultimoRechazoEn!,
            esperaTrasRechazo: const Duration(minutes: 10)),
        isFalse,
        reason: 'la espera tras el rechazo se respeta después de actualizar');
  });

  test('de v2 a la actual (celulares con el APK de prueba): conserva cola y aviso', () async {
    final db = AppDatabase(NativeDatabase.memory(setup: (raw) {
      raw.execute('''
        CREATE TABLE cola_salida (
          client_id TEXT NOT NULL, tipo TEXT NOT NULL, payload TEXT NOT NULL,
          capturado_en INTEGER NOT NULL, estado TEXT NOT NULL DEFAULT 'pendiente',
          intentos INTEGER NOT NULL DEFAULT 0, ultimo_error TEXT,
          creado_en INTEGER NOT NULL DEFAULT (CAST(strftime('%s', CURRENT_TIMESTAMP) AS INTEGER)),
          avisado_en INTEGER NULL,
          PRIMARY KEY (client_id));
        CREATE TABLE cache_datos_campo (
          id INTEGER NOT NULL DEFAULT 1, json TEXT NOT NULL, generado_en INTEGER NOT NULL,
          PRIMARY KEY (id));
        INSERT INTO cola_salida (client_id, tipo, payload, capturado_en, estado, intentos, avisado_en)
        VALUES ('rechazado', 'reporte_diario', '{"client_id":"rechazado"}', 1793700000, 'fallido', 5, 1793700100);
        PRAGMA user_version = 2;
      ''');
    }));
    addTearDown(db.close);

    final fila = await ColaSalidaRepository(db).porClientId('rechazado');

    expect(fila!.estado, 'fallido');
    expect(fila.avisadoEn, isNotNull);
    expect(fila.ultimoRechazoEn, isNull);
  });

  test('de v4 a v5 (HU-19): conserva la cola y crea la de adjuntos', () async {
    final db = AppDatabase(NativeDatabase.memory(setup: (raw) {
      raw.execute('''
        CREATE TABLE cola_salida (
          client_id TEXT NOT NULL, tipo TEXT NOT NULL, payload TEXT NOT NULL,
          capturado_en INTEGER NOT NULL, estado TEXT NOT NULL DEFAULT 'pendiente',
          intentos INTEGER NOT NULL DEFAULT 0, ultimo_error TEXT,
          creado_en INTEGER NOT NULL DEFAULT (CAST(strftime('%s', CURRENT_TIMESTAMP) AS INTEGER)),
          avisado_en INTEGER NULL, ultimo_rechazo_en INTEGER NULL, enviando_desde INTEGER NULL,
          PRIMARY KEY (client_id));
        CREATE TABLE cache_datos_campo (
          id INTEGER NOT NULL DEFAULT 1, json TEXT NOT NULL, generado_en INTEGER NOT NULL,
          PRIMARY KEY (id));
        INSERT INTO cola_salida (client_id, tipo, payload, capturado_en)
        VALUES ('preop', 'preoperacional', '{"client_id":"preop"}', 1793700000);
        PRAGMA user_version = 4;
      ''');
    }));
    addTearDown(db.close);

    expect((await ColaSalidaRepository(db).pendientes()).map((f) => f.clientId), ['preop']);
    final adjuntos = AdjuntosRepository(db);
    await adjuntos.registrar('preop', const [
      NuevoAdjunto(entidad: 'preoperacional', entidadClientId: 'preop', categoria: 'firma', ruta: '/f.png', mime: 'image/png'),
    ]);
    expect(await adjuntos.todos(), hasLength(1));
  });
}
