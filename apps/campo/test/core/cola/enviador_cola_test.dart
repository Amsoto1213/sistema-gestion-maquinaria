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
  // Reloj falso: entre pasadas se adelanta más que la espera tras rechazo.
  late DateTime reloj;
  DateTime ahora() => reloj;
  Future<ResultadoVaciado> otraPasada(EnviadorCola e) {
    reloj = reloj.add(EnviadorCola.esperaTrasRechazo + const Duration(minutes: 1));
    return e.vaciar();
  }

  setUp(() {
    reloj = DateTime(2026, 11, 1, 12);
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

  test('el preoperacional va a su función, no a una tabla', () async {
    await encolar('p', tipo: 'preoperacional');
    final destinos = <String>[];
    final enviador = EnviadorCola(cola, (destino, payload) async => destinos.add(destino));

    await enviador.vaciar();

    expect(destinos, ['rpc:enviar_preoperacional']);
    expect((await cola.porClientId('p'))!.estado, 'enviado');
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
    }, ahora: ahora);

    ResultadoVaciado? ultimo;
    for (var i = 0; i < ColaSalidaRepository.maxIntentos; i++) {
      ultimo = await otraPasada(enviador);
    }
    expect(ultimo!.fallidos, 1);
    expect((await cola.porClientId('malo'))!.estado, 'fallido');

    await otraPasada(enviador);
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

  group('avisos de rechazo', () {
    Future<void> rechazar(String tabla, Map<String, dynamic> payload) async =>
        throw const PostgrestException(message: 'rechazado', code: 'P0001');

    test('cada rechazo avisa al servidor con el intento y lo que se llenó', () async {
      await encolar('malo');
      final avisos = <AvisoRechazo>[];
      final enviador =
          EnviadorCola(cola, rechazar, avisar: (a) async => avisos.add(a), ahora: ahora);

      await otraPasada(enviador);
      await otraPasada(enviador);

      expect(avisos.map((a) => a.intentos), [1, 2]);
      expect(avisos.last.detenido, isFalse);
      expect(avisos.last.datos, {'client_id': 'malo'});
      expect(avisos.last.error, contains('rechazado'));
      expect((await cola.porClientId('malo'))!.avisadoEn, isNotNull);
    });

    test('sin señal no avisa: no es un rechazo', () async {
      await encolar('a');
      var avisos = 0;
      final enviador = EnviadorCola(
        cola,
        (tabla, payload) async => throw const SocketException('sin red'),
        avisar: (a) async => avisos++,
      );

      await enviador.vaciar();

      expect(avisos, 0);
    });

    test('notifica en el celular solo al quinto rechazo, y una vez', () async {
      await encolar('malo');
      final notificados = <String>[];
      final avisos = <AvisoRechazo>[];
      final enviador = EnviadorCola(
        cola,
        rechazar,
        avisar: (a) async => avisos.add(a),
        notificar: (fila) async => notificados.add(fila.clientId),
        ahora: ahora,
      );

      for (var i = 0; i < ColaSalidaRepository.maxIntentos - 1; i++) {
        await otraPasada(enviador);
      }
      expect(notificados, isEmpty);

      await otraPasada(enviador);
      expect(notificados, ['malo']);
      expect(avisos.last.detenido, isTrue);

      await otraPasada(enviador); // ya es fallido: no se envía ni se notifica de nuevo
      expect(notificados, ['malo']);
    });

    test('si el aviso no sale, el reporte sigue igual y el aviso se reintenta después', () async {
      await encolar('malo');
      var avisoFalla = true;
      final avisos = <AvisoRechazo>[];
      final enviador = EnviadorCola(cola, rechazar, avisar: (a) async {
        if (avisoFalla) throw const SocketException('se fue la señal');
        avisos.add(a);
      }, ahora: ahora);

      for (var i = 0; i < ColaSalidaRepository.maxIntentos; i++) {
        await otraPasada(enviador);
      }
      final fila = await cola.porClientId('malo');
      expect(fila!.estado, 'fallido');
      expect(fila.avisadoEn, isNull);

      avisoFalla = false;
      await otraPasada(enviador);

      expect(avisos.single.detenido, isTrue);
      expect((await cola.porClientId('malo'))!.avisadoEn, isNotNull);
    });

    test('un rechazo nuevo borra la marca de avisado hasta que el aviso llegue', () async {
      await encolar('malo');
      await cola.marcarError('malo', 'x');
      await cola.marcarAvisado('malo', DateTime(2026, 11, 1));
      await cola.marcarError('malo', 'sin señal', cuentaIntento: false);
      expect((await cola.porClientId('malo'))!.avisadoEn, isNotNull);

      await cola.marcarError('malo', 'otra vez');
      expect((await cola.porClientId('malo'))!.avisadoEn, isNull);
    });
  });

  group('espera tras un rechazo', () {
    test('varios avisos de red seguidos gastan un solo intento', () async {
      await encolar('malo');
      var llamadas = 0;
      final enviador = EnviadorCola(cola, (tabla, payload) async {
        llamadas++;
        throw const PostgrestException(message: 'rechazado', code: 'P0001');
      }, ahora: ahora);

      // Al volver la señal: datos, wifi... tres pasadas en un minuto.
      await enviador.vaciar();
      reloj = reloj.add(const Duration(seconds: 20));
      await enviador.vaciar();
      reloj = reloj.add(const Duration(seconds: 40));
      final r = await enviador.vaciar();

      expect(llamadas, 1);
      expect((await cola.porClientId('malo'))!.intentos, 1);
      expect(r.completo, isTrue, reason: 'no pide a Android reintentar con espera');

      reloj = reloj.add(EnviadorCola.esperaTrasRechazo);
      await enviador.vaciar();
      expect(llamadas, 2);
    });

    test('Reintentar envía de inmediato, sin esperar', () async {
      await encolar('malo');
      var rechaza = true;
      final enviador = EnviadorCola(cola, (tabla, payload) async {
        if (rechaza) throw const PostgrestException(message: 'rechazado', code: 'P0001');
      }, ahora: ahora);
      for (var i = 0; i < ColaSalidaRepository.maxIntentos; i++) {
        await otraPasada(enviador);
      }
      rechaza = false;

      await cola.reintentarFallidos();
      await enviador.vaciar(); // mismo minuto del último rechazo

      expect((await cola.porClientId('malo'))!.estado, 'enviado');
    });

    test('la app y WorkManager a la vez: un solo envío y un solo intento', () async {
      await encolar('malo');
      var llamadas = 0;
      final puerta = Completer<void>();
      Future<void> rechazarTarde(String tabla, Map<String, dynamic> payload) async {
        llamadas++;
        await puerta.future;
        throw const PostgrestException(message: 'rechazado', code: 'P0001');
      }

      // Dos enviadores distintos sobre la misma base: el de la app y el de
      // la tarea de fondo (no comparten `_enCurso`).
      final app = EnviadorCola(cola, rechazarTarde, ahora: ahora);
      final fondo = EnviadorCola(cola, rechazarTarde, ahora: ahora);
      final a = app.vaciar();
      final b = fondo.vaciar();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      puerta.complete();
      await Future.wait([a, b]);

      expect(llamadas, 1);
      final fila = await cola.porClientId('malo');
      expect(fila!.intentos, 1);
      expect(fila.enviandoDesde, isNull, reason: 'el rechazo libera el apartado');
    });

    test('si otra pasada lo tiene, pide a Android reintentar (puede fallarle)', () async {
      await encolar('a');
      var llamadas = 0;
      final enviador = EnviadorCola(cola, (tabla, payload) async => llamadas++, ahora: ahora);
      await cola.reclamar('a', reloj); // la app lo apartó

      final r = await enviador.vaciar();

      expect(llamadas, 0);
      expect(r.completo, isFalse);
    });

    test('un apartado de una pasada cortada vence solo', () async {
      await encolar('a');
      final t0 = DateTime(2026, 11, 1, 12);

      expect(await cola.reclamar('a', t0), isTrue);
      expect(await cola.reclamar('a', t0.add(const Duration(minutes: 1))), isFalse);
      expect(
        await cola.reclamar(
            'a', t0.add(ColaSalidaRepository.duracionApartado + const Duration(seconds: 1))),
        isTrue,
      );
    });

    test('la falta de señal no activa la espera', () async {
      await encolar('a');
      var llamadas = 0;
      final enviador = EnviadorCola(cola, (tabla, payload) async {
        llamadas++;
        throw const SocketException('sin red');
      }, ahora: ahora);

      await enviador.vaciar();
      await enviador.vaciar();

      expect(llamadas, 2);
    });
  });
}
