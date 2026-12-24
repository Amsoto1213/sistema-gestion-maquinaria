import 'dart:convert';

import 'package:campo/core/adjuntos/adjuntos_repository.dart';
import 'package:campo/core/cola/cola_salida_repository.dart';
import 'package:campo/core/datos_campo/asignacion_campo.dart';
import 'package:campo/core/db/app_database.dart';
import 'package:campo/features/preoperacional/concepto.dart';
import 'package:campo/features/preoperacional/plantilla_preop.dart';
import 'package:campo/features/preoperacional/preoperacional_repository.dart';
import 'package:campo/features/preoperacional/preoperacional_resumen_view.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

const asignacion = AsignacionCampo(
  operadorId: 'op-1',
  obraId: 'obra-1',
  obraNombre: 'Obra Prueba',
  equipoId: 'eq-1',
  equipoCodigo: 'EXC-1',
  equipoDescripcion: 'HITACHI ZX210LC-5B',
  unidad: 'h',
  lecturaAnterior: 1000,
  maxHoras: 24,
);

const plantilla = PlantillaPreop(
  id: 'pl-ex',
  titulo: 'EXCAVADORAS',
  codigoFormato: 'FT-SST-001-EX',
  version: 2,
  items: [
    ItemPlantilla(id: 'i1', numero: 1, seccion: 'A', seccionOrden: 1, texto: 'Frenos', critico: true),
    ItemPlantilla(id: 'i2', numero: 2, seccion: 'A', seccionOrden: 1, texto: 'Luces', critico: false),
  ],
);

void main() {
  late AppDatabase db;
  late ColaSalidaRepository cola;
  late bool hayRed;
  Map<String, dynamic>? remoto;
  // 13 oct 2026, 10:00 en Colombia
  final ahora = DateTime.utc(2026, 10, 13, 15);

  PreoperacionalRepository crear() => PreoperacionalRepository(
        cola: cola,
        vaciarCola: () async {
          if (!hayRed) throw Exception('sin señal');
        },
        consultarRemoto: (fecha, equipoId) async {
          if (!hayRed) throw Exception('sin señal');
          return remoto;
        },
        ahora: () => ahora,
      );

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    cola = ColaSalidaRepository(db);
    hayRed = false;
    remoto = null;
  });

  tearDown(() => db.close());

  test('sin señal guarda en la cola el payload que espera enviar_preoperacional', () async {
    final repo = crear();
    final concepto = await repo.enviar(
      asignacion: asignacion,
      plantilla: plantilla,
      calificaciones: {'i1': Calificacion.bueno, 'i2': Calificacion.malo},
      observaciones: {'i2': '  Fundida la delantera '},
      lecturaInicial: 1002,
    );
    expect(concepto, Concepto.restringido);

    final filas = await cola.deTipo('preoperacional');
    expect(filas, hasLength(1));
    final p = jsonDecode(filas.single.payload) as Map<String, dynamic>;
    expect(p['client_id'], filas.single.clientId);
    expect(p['equipo_id'], 'eq-1');
    expect(p['plantilla_id'], 'pl-ex');
    expect(p['capturado_en'], '2026-10-13T15:00:00.000Z');
    expect(p['lectura_inicial'], 1002);
    expect(p['lectura_corregida'], isTrue, reason: 'distinta del último final');
    final items = (p['items'] as List).cast<Map<String, dynamic>>();
    expect(items.map((i) => i['plantilla_item_id']), ['i1', 'i2']);
    expect(items.map((i) => i['calificacion']), ['B', 'M']);
    expect(items[1]['observacion'], 'Fundida la delantera');
    expect(items[0]['observacion'], isNull);
    expect(items.map((i) => i['client_id']).toSet(), hasLength(2), reason: 'un client_id por ítem');
  });

  test('un borrador incompleto no se envía', () async {
    final repo = crear();
    expect(
      () => repo.enviar(
        asignacion: asignacion,
        plantilla: plantilla,
        calificaciones: {'i1': Calificacion.bueno},
        observaciones: {},
        lecturaInicial: 1000,
      ),
      throwsStateError,
    );
    expect(await cola.deTipo('preoperacional'), isEmpty);
  });

  test('sin señal, el de hoy sale de la cola con el concepto del celular', () async {
    final repo = crear();
    await repo.enviar(
      asignacion: asignacion,
      plantilla: plantilla,
      calificaciones: {'i1': Calificacion.malo, 'i2': Calificacion.bueno},
      observaciones: {'i1': 'No frena'},
      lecturaInicial: 1000,
    );

    final hoy = (await repo.deHoy('eq-1'))!;
    expect(hoy.concepto, Concepto.noApto);
    expect(hoy.enviado, isFalse);
    expect(hoy.itemsMalos.single.numero, 1);
    expect(hoy.itemsMalos.single.critico, isTrue);
    expect(hoy.itemsMalos.single.observacion, 'No frena');
    // De otro equipo: no cuenta.
    expect(await repo.deHoy('eq-2'), isNull);
  });

  test('enviado, manda lo del servidor (concepto, a revisar, Vo.Bo.)', () async {
    hayRed = true;
    remoto = {
      'concepto': 'RESTR',
      'estado': 'a_revisar',
      'vobo_en': '2026-10-13T16:00:00Z',
      'preoperacional_items': [
        {
          'calificacion': 'M',
          'observacion': 'Fundida',
          'plantilla_items': {'numero': 2, 'texto': 'Luces', 'critico': false},
        },
        {'calificacion': 'B', 'observacion': null, 'plantilla_items': {'numero': 1}},
      ],
    };
    final repo = crear();
    await repo.enviar(
      asignacion: asignacion,
      plantilla: plantilla,
      calificaciones: {'i1': Calificacion.bueno, 'i2': Calificacion.malo},
      observaciones: {'i2': 'Fundida'},
      lecturaInicial: 1000,
    );
    await cola.marcarEnviado((await cola.deTipo('preoperacional')).single.clientId);

    final hoy = (await repo.deHoy('eq-1'))!;
    expect(hoy.enviado, isTrue);
    expect(hoy.concepto, Concepto.restringido);
    expect(hoy.aRevisar, isTrue);
    expect(hoy.conVobo, isTrue);
    expect(instruccionPreop(hoy), contains('autorizó'));
    expect(estadoEnvioPreop(hoy), contains('Con Vo.Bo.'));
    expect(hoy.itemsMalos.single.texto, 'Luces');
  });

  test('NO APTO liberado por la administradora ya no bloquea el equipo', () async {
    hayRed = true;
    remoto = {
      'concepto': 'NO_APTO',
      'estado': 'enviado',
      'vobo_en': null,
      'liberado_en': '2026-10-13T17:00:00Z',
      'preoperacional_items': [],
    };
    final hoy = (await crear().deHoy('eq-1'))!;
    expect(hoy.concepto, Concepto.noApto);
    expect(hoy.liberado, isTrue);
    expect(hoy.bloqueaEquipo, isFalse);
    expect(instruccionPreop(hoy), contains('liberó'));

    remoto = {...remoto!, 'liberado_en': null};
    final sinLiberar = (await crear().deHoy('eq-1'))!;
    expect(sinLiberar.bloqueaEquipo, isTrue);
    expect(instruccionPreop(sinLiberar), contains('NO opere'));
  });

  test('tras reinstalar (cola vacía) lo trae del servidor', () async {
    hayRed = true;
    remoto = {'concepto': 'APTO', 'estado': 'enviado', 'vobo_en': null, 'preoperacional_items': []};
    final hoy = (await crear().deHoy('eq-1'))!;
    expect(hoy.concepto, Concepto.apto);
    expect(hoy.enviado, isTrue);
    expect(hoy.conVobo, isFalse);
    expect(estadoEnvioPreop(hoy), 'Enviado.');

    remoto = {...remoto!, 'concepto': 'RESTR'};
    final restringido = (await crear().deHoy('eq-1'))!;
    expect(instruccionPreop(restringido), contains('solo con autorización'));
    expect(estadoEnvioPreop(restringido), 'Enviado. Pendiente de Vo.Bo.');
  });

  test('un preoperacional de ayer no es el de hoy', () async {
    await cola.encolar(
      clientId: 'ayer',
      tipo: 'preoperacional',
      payloadJson: jsonEncode({'equipo_id': 'eq-1', 'concepto_celular': 'APTO'}),
      capturadoEn: DateTime.utc(2026, 10, 12, 15),
    );
    expect(await crear().deHoy('eq-1'), isNull);
  });

  test('registra la foto de cada M con el client_id del ítem y la firma con el del reporte', () async {
    final adjuntos = AdjuntosRepository(db);
    final repo = PreoperacionalRepository(
      cola: cola,
      adjuntos: adjuntos,
      vaciarCola: () async => throw Exception('sin señal'),
      consultarRemoto: (f, e) async => throw Exception('sin señal'),
      ahora: () => ahora,
    );
    await repo.enviar(
      asignacion: asignacion,
      plantilla: plantilla,
      calificaciones: {'i1': Calificacion.malo, 'i2': Calificacion.malo},
      observaciones: {'i1': 'No frena', 'i2': ''},
      lecturaInicial: 1000,
      fotos: {'i1': '/fotos/i1.jpg'},
      sinFoto: {'i2'},
      firma: '/firmas/op.png',
    );

    final fila = (await cola.deTipo('preoperacional')).single;
    final p = jsonDecode(fila.payload) as Map<String, dynamic>;
    final items = {for (final i in p['items'] as List) i['plantilla_item_id']: i};
    final guardados = await adjuntos.todos();
    expect(guardados, hasLength(2));
    final foto = guardados.singleWhere((a) => a.categoria == 'foto');
    expect(foto.entidad, 'preoperacional_item');
    expect(foto.entidadClientId, items['i1']['client_id']);
    expect(foto.reporteClientId, fila.clientId);
    expect(foto.ruta, '/fotos/i1.jpg');
    final firma = guardados.singleWhere((a) => a.categoria == 'firma');
    expect(firma.entidad, 'preoperacional');
    expect(firma.entidadClientId, fila.clientId);
    expect(firma.mime, 'image/png');
    // El M sin foto llega igual, con la nota para la administradora (regla 3).
    expect(items['i2']['observacion'], PreoperacionalRepository.notaSinFoto);
    expect(items['i1']['observacion'], 'No frena');
    // Mientras el reporte no llegue, ninguna sube.
    expect(await adjuntos.listosParaSubir(), isEmpty);
  });
}
