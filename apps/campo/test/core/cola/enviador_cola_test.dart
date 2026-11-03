import 'dart:async';
import 'dart:io';

import 'package:campo/core/cola/cola_salida_repository.dart';
import 'package:campo/core/cola/enviador_cola.dart';
import 'package:campo/core/db/app_database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late AppDatabase db;
  late ColaSalidaRepository cola;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    cola = ColaSalidaRepository(db);
  });

  tearDown(() => db.close());

  Future<void> encolar(String id, {int hora = 8, String tipo = 'reporte_diario'}) {
    return cola.encolar(
      clientId: id,
      tipo: tipo,
      payloadJson: '{"client_id":"$id"}',
      capturadoEn: DateTime(2026, 11, 1, hora),
    );
  }

  test('envía a su tabla y marca enviado', () async {
    await encolar('a');
    final tablas = <String>[];
    final enviador = EnviadorCola(cola, (tabla, payload) async => tablas.add(tabla));

    final r = await enviador.vaciar();

    expect(tablas, ['reportes_diarios']);
    expect(r.enviados, 1);
    expect(r.completo, isTrue);
    expect((await cola.porClientId('a'))!.estado, 'enviado');
  });

  test('sin señal: no gasta intentos, se detiene y pide reintento', () async {
    await encolar('a', hora: 8);
    await encolar('b', hora: 9);
    var llamadas = 0;
    final enviador = EnviadorCola(cola, (tabla, payload) async {
      llamadas++;
      throw const SocketException('sin red');
    });

    final r = await enviador.vaciar();

    expect(llamadas, 1);
    expect(r.porReintentar, 2);
    expect(r.completo, isFalse);
    final a = await cola.porClientId('a');
    expect(a!.estado, 'error');
    expect(a.intentos, 0);
    expect((await cola.porClientId('b'))!.estado, 'pendiente');
  });

  test('un rechazo del servidor no detiene a los demás', () async {
    await encolar('malo', hora: 8);
    await encolar('bueno', hora: 9);
    final enviador = EnviadorCola(cola, (tabla, payload) async {
      if (payload['client_id'] == 'malo') {
        throw const PostgrestException(message: 'rechazado', code: '23503');
      }
    });

    final r = await enviador.vaciar();

    expect(r.enviados, 1);
    expect(r.completo, isTrue);
    final malo = await cola.porClientId('malo');
    expect(malo!.estado, 'error');
    expect(malo.intentos, 1);
    expect((await cola.porClientId('bueno'))!.estado, 'enviado');
  });

  test('al quinto rechazo pasa a fallido y deja de intentarse', () async {
    await encolar('malo');
    var llamadas = 0;
    final enviador = EnviadorCola(cola, (tabla, payload) async {
      llamadas++;
      throw const PostgrestException(message: 'rechazado', code: '23503');
    });

    ResultadoVaciado? ultimo;
    for (var i = 0; i < ColaSalidaRepository.maxIntentos; i++) {
      ultimo = await enviador.vaciar();
    }
    expect(ultimo!.fallidos, 1);
    expect((await cola.porClientId('malo'))!.estado, 'fallido');

    await enviador.vaciar();
    expect(llamadas, ColaSalidaRepository.maxIntentos);
  });

  test('un tipo sin enviador se salta y no pide reintento', () async {
    await encolar('x', tipo: 'prueba');
    final enviador = EnviadorCola(cola, (tabla, payload) async => fail('no debe enviarse'));

    final r = await enviador.vaciar();

    expect(r.completo, isTrue);
    expect((await cola.porClientId('x'))!.estado, 'pendiente');
  });

  test('dos llamadas a la vez comparten la misma pasada', () async {
    await encolar('a');
    var llamadas = 0;
    final puerta = Completer<void>();
    final enviador = EnviadorCola(cola, (tabla, payload) async {
      llamadas++;
      await puerta.future;
    });

    final primera = enviador.vaciar();
    final segunda = enviador.vaciar();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    puerta.complete();
    await Future.wait([primera, segunda]);

    expect(llamadas, 1);
    expect((await cola.porClientId('a'))!.estado, 'enviado');
  });
}
