import 'package:campo/core/db/app_database.dart';
import 'package:campo/core/cola/cola_salida_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late ColaSalidaRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = ColaSalidaRepository(db);
  });

  tearDown(() => db.close());

  test('encolar guarda el registro como pendiente', () async {
    final ahora = DateTime(2026, 10, 13, 8, 0);
    await repo.encolar(
      clientId: 'a-1',
      tipo: 'reporte_diario',
      payloadJson: '{"client_id":"a-1"}',
      capturadoEn: ahora,
    );

    final pendientes = await repo.pendientes();
    expect(pendientes, hasLength(1));
    expect(pendientes.single.clientId, 'a-1');
    expect(pendientes.single.estado, 'pendiente');
    expect(pendientes.single.intentos, 0);
  });

  test('marcarEnviado lo saca de pendientes', () async {
    final ahora = DateTime(2026, 10, 13);
    await repo.encolar(
      clientId: 'a-2',
      tipo: 'reporte_diario',
      payloadJson: '{}',
      capturadoEn: ahora,
    );

    await repo.marcarEnviado('a-2');

    expect(await repo.pendientes(), isEmpty);
    final fila = await repo.porClientId('a-2');
    expect(fila!.estado, 'enviado');
  });

  test('marcarError suma intentos y guarda el motivo', () async {
    final ahora = DateTime(2026, 10, 13);
    await repo.encolar(
      clientId: 'a-3',
      tipo: 'reporte_diario',
      payloadJson: '{}',
      capturadoEn: ahora,
    );

    await repo.marcarError('a-3', 'sin señal');
    await repo.marcarError('a-3', 'sin señal otra vez');

    final fila = await repo.porClientId('a-3');
    expect(fila!.estado, 'error');
    expect(fila.intentos, 2);
    expect(fila.ultimoError, 'sin señal otra vez');
  });

  test('un envío con error sigue en pendientes: se reintenta', () async {
    await repo.encolar(
      clientId: 'e-1',
      tipo: 'reporte_diario',
      payloadJson: '{}',
      capturadoEn: DateTime(2026, 10, 13),
    );
    await repo.marcarError('e-1', 'sin señal');

    final pendientes = await repo.pendientes();
    expect(pendientes.map((f) => f.clientId), ['e-1']);
  });

  test('sin contar intento (sin señal) nunca llega a fallido', () async {
    await repo.encolar(clientId: 'r', tipo: 'reporte_diario', payloadJson: '{}', capturadoEn: DateTime(2026, 11, 1));
    for (var i = 0; i < 20; i++) {
      await repo.marcarError('r', 'sin señal', cuentaIntento: false);
    }

    final fila = await repo.porClientId('r');
    expect(fila!.estado, 'error');
    expect(fila.intentos, 0);
  });

  test('al llegar al tope pasa a fallido: sale de pendientes, no de sinEnviar', () async {
    await repo.encolar(clientId: 'f', tipo: 'reporte_diario', payloadJson: '{}', capturadoEn: DateTime(2026, 11, 1));
    for (var i = 0; i < ColaSalidaRepository.maxIntentos; i++) {
      await repo.marcarError('f', 'rechazado');
    }

    expect((await repo.porClientId('f'))!.estado, 'fallido');
    expect(await repo.pendientes(), isEmpty);
    expect((await repo.sinEnviar()).map((x) => x.clientId), ['f']);
  });

  test('reintentarFallidos los devuelve a la cola con el contador en cero', () async {
    await repo.encolar(clientId: 'f', tipo: 'reporte_diario', payloadJson: '{}', capturadoEn: DateTime(2026, 11, 1));
    for (var i = 0; i < ColaSalidaRepository.maxIntentos; i++) {
      await repo.marcarError('f', 'rechazado');
    }

    await repo.reintentarFallidos();

    final fila = await repo.porClientId('f');
    expect(fila!.estado, 'pendiente');
    expect(fila.intentos, 0);
    expect(await repo.pendientes(), hasLength(1));
  });

  test('deTipo trae solo ese tipo, el más reciente primero', () async {
    await repo.encolar(clientId: 'r-1', tipo: 'reporte_diario', payloadJson: '{}', capturadoEn: DateTime(2026, 10, 12));
    await repo.encolar(clientId: 'r-2', tipo: 'reporte_diario', payloadJson: '{}', capturadoEn: DateTime(2026, 10, 13));
    await repo.encolar(clientId: 'o-1', tipo: 'otro', payloadJson: '{}', capturadoEn: DateTime(2026, 10, 14));

    final filas = await repo.deTipo('reporte_diario');
    expect(filas.map((f) => f.clientId), ['r-2', 'r-1']);
  });

  test('reenviar el mismo client_id no duplica la fila (reintento)', () async {
    final ahora = DateTime(2026, 10, 13);
    for (var i = 0; i < 3; i++) {
      await repo.encolar(
        clientId: 'a-4',
        tipo: 'reporte_diario',
        payloadJson: '{"intento":$i}',
        capturadoEn: ahora,
      );
    }

    final pendientes = await repo.pendientes();
    expect(pendientes, hasLength(1));
    expect(pendientes.single.payload, '{"intento":2}');
  });

  test('pendientes se ordenan por capturado_en', () async {
    await repo.encolar(
      clientId: 'tarde',
      tipo: 'reporte_diario',
      payloadJson: '{}',
      capturadoEn: DateTime(2026, 10, 13, 15),
    );
    await repo.encolar(
      clientId: 'temprano',
      tipo: 'reporte_diario',
      payloadJson: '{}',
      capturadoEn: DateTime(2026, 10, 13, 6),
    );

    final pendientes = await repo.pendientes();
    expect(pendientes.map((f) => f.clientId), ['temprano', 'tarde']);
  });

  test('borrarTodo vacía la cola (al cerrar sesión sin pendientes)', () async {
    await repo.encolar(
      clientId: 'x-1',
      tipo: 'reporte_diario',
      payloadJson: '{}',
      capturadoEn: DateTime(2026, 10, 13),
    );
    await repo.marcarEnviado('x-1');

    await repo.borrarTodo();

    expect(await repo.porClientId('x-1'), isNull);
  });
}
