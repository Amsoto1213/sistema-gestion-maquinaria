import 'package:campo/core/cola/cola_salida_repository.dart';
import 'package:campo/core/db/app_database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Un celular con la versión anterior de la app (esquema v1) y reportes sin
/// enviar se actualiza con el APK nuevo: la cola no se pierde.
void main() {
  test('de v1 a v2: agrega avisado_en y conserva la cola', () async {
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
    expect((await cola.pendientes()).map((f) => f.clientId), ['sin-enviar']);
  });
}
