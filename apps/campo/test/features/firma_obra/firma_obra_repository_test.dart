import 'dart:convert';

import 'package:campo/core/adjuntos/adjuntos_repository.dart';
import 'package:campo/core/cola/cola_salida_repository.dart';
import 'package:campo/core/db/app_database.dart';
import 'package:campo/features/firma_obra/firma_obra_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late ColaSalidaRepository cola;
  late AdjuntosRepository adjuntos;
  Map<String, dynamic>? datos;
  var copias = 0;
  // 13 oct 2026, 10:00 en Colombia
  final ahora = DateTime.utc(2026, 10, 13, 15);

  FirmaObraRepository crear() => FirmaObraRepository(
        cola: cola,
        adjuntos: adjuntos,
        vaciarCola: () async => throw Exception('sin señal'),
        leerDatos: () async => datos,
        copiar: (ruta) async => '$ruta-${++copias}',
        ahora: () => ahora,
      );

  Future<void> control(String id, DateTime cuando, {bool enviado = false, String? representante}) async {
    await cola.encolar(
      clientId: id,
      tipo: 'reporte_diario',
      payloadJson: jsonEncode({
        'client_id': id,
        'equipo_id': 'eq-1',
        'lectura_final': 1000,
        if (representante != null) ...{
          'representante_nombre': representante,
          'representante_cedula': '9',
          'representante_firmado_en': cuando.toIso8601String(),
        },
      }),
      capturadoEn: cuando,
    );
    if (enviado) await cola.marcarEnviado(id);
  }

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    cola = ColaSalidaRepository(db);
    adjuntos = AdjuntosRepository(db);
    copias = 0;
    datos = {
      'generado_en': '2026-10-13T12:00:00Z',
      'asignacion': {
        'equipo': {'id': 'eq-1', 'codigo': 'EXC-1', 'unidad': 'h'},
      },
      'firmas_pendientes': [
        {'client_id': 's1', 'fecha': '2026-10-11', 'equipo': 'EXC-1', 'unidad': 'h', 'trabajado': 8.5, 'lectura_final': 990},
        {'client_id': 's2', 'fecha': '2026-10-12', 'equipo': 'EXC-1', 'unidad': 'h', 'lectura_final': 998},
      ],
    };
  });
  tearDown(() => db.close());

  const firma = FirmaRepresentante(nombre: ' Ing. Mejía ', cedula: '123', ruta: '/f.png');

  test('junta lo del servidor con lo del celular que el servidor no conocía', () async {
    await control('viejo-ya-firmado-en-otro-lado', DateTime.utc(2026, 10, 10, 15), enviado: true);
    await control('hoy', ahora, enviado: true);
    await control('sin-enviar', DateTime.utc(2026, 10, 9, 15));
    await control('con-firma', ahora, representante: 'Ana');
    final p = await crear().pendientes();
    expect(p.map((c) => c.clientId), ['hoy', 's2', 's1', 'sin-enviar']);
    expect(p.first.equipo, 'EXC-1');
    expect(p[2].fechaLegible, '11/10/2026');
  });

  test('sin datos guardados igual muestra los del celular', () async {
    datos = null;
    await control('hoy', ahora);
    expect((await crear().pendientes()).single.clientId, 'hoy');
  });

  test('firmar varios días sin señal: una fila en la cola y una imagen por reporte', () async {
    final repo = crear();
    await repo.firmar(['s1', 's2'], firma);

    final fila = (await cola.deTipo('firma_obra')).single;
    final p = jsonDecode(fila.payload) as Map<String, dynamic>;
    expect(p['client_id'], fila.clientId);
    expect(p['nombre'], 'Ing. Mejía');
    expect(p['reportes'], ['s1', 's2']);
    expect(p['firmado_en'], '2026-10-13T15:00:00.000Z');

    final imagenes = await adjuntos.todos();
    expect({for (final a in imagenes) a.entidadClientId: a.ruta}, {'s1': '/f.png', 's2': '/f.png-1'});
    expect(imagenes.every((a) => a.orden == 2 && a.categoria == 'firma' && a.entidad == 'reporte_diario'), isTrue);
    expect(await repo.pendientes(), isEmpty);
  });

  test('la imagen espera a que su reporte llegue al servidor', () async {
    await control('hoy', ahora);
    await crear().firmar(['hoy'], firma);
    expect(await adjuntos.listosParaSubir(), isEmpty);
    await cola.marcarEnviado('hoy');
    expect(await adjuntos.listosParaSubir(), hasLength(1));
  });

  test('recuerda al último que firmó, en el reporte o después', () async {
    final repo = crear();
    expect(await repo.ultimoRepresentante(), isNull);
    await control('a', DateTime.utc(2026, 10, 12, 15), representante: 'Ana');
    expect((await repo.ultimoRepresentante())!.nombre, 'Ana');
    await repo.firmar(['s1'], firma);
    expect((await repo.ultimoRepresentante())!.nombre, 'Ing. Mejía');
  });

  test('un reporte ya firmado aquí no se firma dos veces', () async {
    final repo = crear();
    await repo.firmar(['s1'], firma);
    await repo.firmar(['s1'], const FirmaRepresentante(nombre: 'Otro', cedula: '9', ruta: '/g.png'));
    expect(await cola.deTipo('firma_obra'), hasLength(1));
    expect((await adjuntos.todos()).single.ruta, '/f.png');
  });
}
