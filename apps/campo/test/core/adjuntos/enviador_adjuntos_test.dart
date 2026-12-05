import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:campo/core/adjuntos/adjuntos_repository.dart';
import 'package:campo/core/adjuntos/enviador_adjuntos.dart';
import 'package:campo/core/cola/cola_salida_repository.dart';
import 'package:campo/core/cola/enviador_cola.dart';
import 'package:campo/core/db/app_database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late AppDatabase db;
  late ColaSalidaRepository cola;
  late AdjuntosRepository repo;
  late Directory dir;
  late DateTime reloj;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    cola = ColaSalidaRepository(db);
    repo = AdjuntosRepository(db);
    dir = await Directory.systemTemp.createTemp('adjuntos_');
    reloj = DateTime(2026, 12, 7, 8);
  });

  tearDown(() async {
    await db.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<String> archivo(String nombre) async {
    final f = File('${dir.path}/$nombre');
    await f.writeAsBytes([1, 2, 3]);
    return f.path;
  }

  Future<void> reporte(String id) => cola.encolar(
        clientId: id,
        tipo: 'preoperacional',
        payloadJson: '{"client_id":"$id"}',
        capturadoEn: DateTime(2026, 12, 7, 7),
      );

  Future<void> fotoDe(String reporteId, String itemId, String ruta) => repo.registrar(reporteId, [
        NuevoAdjunto(
          entidad: 'preoperacional_item',
          entidadClientId: itemId,
          categoria: 'foto',
          ruta: ruta,
          mime: 'image/jpeg',
        ),
      ]);

  EnviadorAdjuntos enviador(SubirArchivo subir) =>
      EnviadorAdjuntos(repo, subir, ahora: () => reloj = reloj.add(const Duration(minutes: 10)));

  test('la foto espera a que su reporte llegue al servidor', () async {
    await reporte('r1');
    await fotoDe('r1', 'item-1', await archivo('a.jpg'));
    final subidos = <String>[];
    final e = enviador((a, _) async => subidos.add(a.entidadClientId));

    expect((await e.vaciar()).subidos, 0);
    await cola.marcarEnviado('r1');
    expect((await e.vaciar()).subidos, 1);
    expect(subidos, ['item-1']);
  });

  test('con la confirmación se borran la fila y el archivo del celular', () async {
    final ruta = await archivo('a.jpg');
    await fotoDe('r1', 'item-1', ruta); // el reporte ya no está en la cola: llegó
    Uint8List? recibido;
    await enviador((a, bytes) async => recibido = bytes).vaciar();

    expect(recibido, [1, 2, 3]);
    expect(await repo.todos(), isEmpty);
    expect(await File(ruta).exists(), isFalse);
  });

  test('sin señal el archivo se queda y se reintenta después', () async {
    final ruta = await archivo('a.jpg');
    await fotoDe('r1', 'item-1', ruta);
    await fotoDe('r1', 'item-2', await archivo('b.jpg'));
    final r = await enviador((a, b) async => throw const SocketException('sin red')).vaciar();

    expect(r.porReintentar, 2);
    final filas = await repo.todos();
    expect(filas.map((f) => f.estado), everyElement('pendiente'));
    expect(filas.map((f) => f.intentos), everyElement(0));
    expect(await File(ruta).exists(), isTrue);
  });

  test('tras varios rechazos del servidor queda fallido y el archivo no se borra', () async {
    final ruta = await archivo('a.jpg');
    await fotoDe('r1', 'item-1', ruta);
    final e = enviador((a, b) async => throw FunctionException(status: 400, details: {'error': 'x'}));
    for (var i = 0; i < AdjuntosRepository.maxIntentos; i++) {
      await e.vaciar();
    }

    final fila = (await repo.todos()).single;
    expect(fila.estado, 'fallido');
    expect(await File(ruta).exists(), isTrue);
    expect(await repo.listosParaSubir(), isEmpty);

    await repo.reintentarFallidos();
    expect(await repo.listosParaSubir(), hasLength(1));
  });

  test('si el archivo ya no existe queda fallido sin intentar subirlo', () async {
    await fotoDe('r1', 'item-1', '${dir.path}/no-existe.jpg');
    var llamadas = 0;
    await enviador((a, b) async => llamadas++).vaciar();

    expect(llamadas, 0);
    expect((await repo.todos()).single.estado, 'fallido');
  });

  test('registrar otra vez el mismo adjunto reemplaza el archivo', () async {
    await fotoDe('r1', 'item-1', '/vieja.jpg');
    await fotoDe('r1', 'item-1', '/nueva.jpg');

    final filas = await repo.todos();
    expect(filas, hasLength(1));
    expect(filas.single.ruta, '/nueva.jpg');
  });

  test('una pasada de la cola sube los adjuntos después de los reportes', () async {
    await reporte('r1');
    await fotoDe('r1', 'item-1', await archivo('a.jpg'));
    final orden = <String>[];
    final e = EnviadorCola(
      cola,
      (tabla, payload) async => orden.add('reporte'),
      adjuntos: enviador((a, b) async => orden.add('foto')),
    );

    final r = await e.vaciar();
    expect(orden, ['reporte', 'foto']);
    expect(r.completo, isTrue);
  });

  test('sin señal para los reportes no intenta los adjuntos', () async {
    await reporte('r1');
    await fotoDe('r0', 'item-0', await archivo('a.jpg')); // de un reporte que ya llegó
    var fotos = 0;
    final e = EnviadorCola(
      cola,
      (tabla, payload) async => throw TimeoutException('sin red'),
      adjuntos: enviador((a, b) async => fotos++),
    );

    expect((await e.vaciar()).completo, isFalse);
    expect(fotos, 0);
  });
}
