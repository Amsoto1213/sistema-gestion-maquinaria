import 'dart:convert';
import 'dart:io';

import 'package:campo/core/adjuntos/adjuntos_repository.dart';
import 'package:campo/core/adjuntos/captura.dart';
import 'package:campo/core/cola/cola_salida_repository.dart';
import 'package:campo/core/cola/enviador_cola.dart';
import 'package:campo/core/datos_campo/asignacion_campo.dart';
import 'package:campo/core/db/app_database.dart';
import 'package:campo/core/providers.dart';
import 'package:campo/features/novedades/novedades_repository.dart';
import 'package:campo/features/novedades/reportar_novedad_page.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _CapturaFalsa extends CapturaAdjuntos {
  final descartadas = <String?>[];
  @override
  Future<String?> foto() async => '/falsa/foto.jpg';
  @override
  Future<void> descartar(String? ruta) async => descartadas.add(ruta);
}

const asignacion = AsignacionCampo(
  operadorId: 'op-1',
  obraId: 'o1',
  obraNombre: 'Mahates',
  equipoId: 'eq-1',
  equipoCodigo: 'EXC-02',
  equipoDescripcion: 'CAT 320',
  unidad: 'h',
  lecturaAnterior: null,
  maxHoras: 24,
);

void main() {
  late AppDatabase db;
  late ColaSalidaRepository cola;
  late AdjuntosRepository adjuntos;
  late List<(String, Map<String, dynamic>)> enviados;
  late bool haySenal;
  Map<String, dynamic> servidor = {};
  String? persona;
  final hoy = DateTime.utc(2026, 12, 23, 18);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    cola = ColaSalidaRepository(db);
    adjuntos = AdjuntosRepository(db);
    enviados = [];
    haySenal = true;
    persona = 'op-1';
    servidor = {'bloqueo': null, 'novedades': <dynamic>[]};
  });
  tearDown(() => db.close());

  NovedadesRepository repo({void Function()? alTraer}) {
    final enviador = EnviadorCola(cola, (destino, payload) async {
      if (!haySenal) throw const SocketException('sin red');
      enviados.add((destino, payload));
    });
    return NovedadesRepository(
      db,
      cola,
      adjuntos: adjuntos,
      vaciarCola: enviador.vaciar,
      quien: () => persona,
      ahora: () => hoy,
      traer: () async {
        if (!haySenal) throw Exception('sin red');
        alTraer?.call();
        return servidor;
      },
    );
  }

  test('con señal sale por la función del servidor, con sus fotos', () async {
    final salio = await repo().reportar(
        asignacion: asignacion, que: TipoNovedad.dano, descripcion: ' Manguera rota ', fotos: ['/a.jpg', '/b.jpg']);
    expect(salio, isTrue);
    final (destino, p) = enviados.single;
    expect(destino, 'rpc:reportar_novedad');
    expect((p['tipo'], p['descripcion'], p['equipo_id'], p['obra_id'], p['capturado_en']),
        ('dano', 'Manguera rota', 'eq-1', 'o1', '2026-12-23T18:00:00.000Z'));
    final fotos = await adjuntos.todos();
    expect(fotos.map((f) => (f.entidad, f.entidadClientId, f.categoria, f.orden)),
        [('novedad', p['client_id'], 'foto', 1), ('novedad', p['client_id'], 'foto', 2)]);
  });

  test('sin señal queda guardada, sale en la lista y se envía al volver', () async {
    haySenal = false;
    final r = repo();
    expect(await r.reportar(asignacion: asignacion, que: TipoNovedad.inconveniente, descripcion: 'Vía cerrada'), isFalse);
    var lista = await r.obtener();
    expect(lista.sinSenal, isTrue);
    expect(lista.novedades.single.estado, EstadoNovedad.sinEnviar);
    haySenal = true;
    await r.intentarEnviar();
    expect(enviados, hasLength(1));
    lista = await r.obtener();
    expect(lista.novedades.single.estado, EstadoNovedad.reportada);
  });

  test('muestra lo que decidió la administradora, sin repetir la del celular', () async {
    final r = repo();
    await r.reportar(asignacion: asignacion, que: TipoNovedad.dano, descripcion: 'Manguera rota');
    final id = enviados.single.$2['client_id'];
    servidor = {
      'bloqueo': {'equipo': 'EXC-02', 'motivo': 'Manguera rota'},
      'novedades': [
        {'client_id': id, 'equipo': 'EXC-02', 'tipo': 'dano', 'descripcion': 'Manguera rota', 'abierta_en': '2026-12-23T18:00:00Z', 'resultado': 'bloqueada'},
        {'client_id': 'vieja', 'tipo': 'inconveniente', 'descripcion': 'Vía cerrada', 'abierta_en': '2026-12-20T18:00:00Z', 'resultado': 'descartada', 'nota_cierre': 'Ya abrieron'},
      ],
    };
    final lista = await r.obtener();
    expect(lista.novedades.map((n) => n.textoEstado), ['Equipo bloqueado. No lo opere.', 'Descartada: Ya abrieron']);
    haySenal = false; // el bloqueo se sigue viendo sin señal
    expect((await r.bloqueo())?.equipo, 'EXC-02');
  });

  test('si cambió la persona mientras llegaba, no se guarda', () async {
    servidor = {'bloqueo': {'equipo': 'X', 'motivo': 'y'}, 'novedades': <dynamic>[]};
    final r = repo(alTraer: () => persona = 'otra');
    await r.refrescar();
    expect(await r.bloqueo(), isNull);
  });

  Future<(_CapturaFalsa, List<bool?>)> abrir(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final captura = _CapturaFalsa();
    final salidas = <bool?>[];
    await tester.pumpWidget(ProviderScope(
      overrides: [
        novedadesRepositoryProvider.overrideWithValue(repo()),
        capturaAdjuntosProvider.overrideWithValue(captura),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () async => salidas.add(await Navigator.of(c)
                .push<bool>(MaterialPageRoute(builder: (_) => const ReportarNovedadPage(asignacion: asignacion)))),
            child: const Text('abrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    return (captura, salidas);
  }

  testWidgets('pide qué pasó, avisa si es un daño y envía con foto', (tester) async {
    final (captura, salidas) = await abrir(tester);
    await tester.tap(find.byKey(const Key('enviar-novedad')));
    await tester.pump();
    expect(find.text('Escoja qué pasó.'), findsOneWidget);
    expect(find.byKey(const Key('aviso-peligro')), findsNothing);
    await tester.tap(find.byKey(const Key('tipo-dano')));
    await tester.pump();
    expect(find.byKey(const Key('aviso-peligro')), findsOneWidget);
    await tester.tap(find.byKey(const Key('enviar-novedad')));
    await tester.pump();
    expect(find.text('Escriba qué pasó.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('que-paso')), 'Se rompió una manguera');
    await tester.tap(find.byKey(const Key('foto')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('enviar-novedad')));
    await tester.pumpAndSettle();
    expect(salidas, [true]);
    expect(captura.descartadas, isEmpty);
    final fila = (await cola.deTipo('novedad')).single;
    expect((jsonDecode(fila.payload) as Map)['descripcion'], 'Se rompió una manguera');
  });

  testWidgets('si se devuelve sin enviar, no guarda nada y borra las fotos', (tester) async {
    final (captura, salidas) = await abrir(tester);
    await tester.tap(find.byKey(const Key('foto')));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(salidas, [null]);
    expect(captura.descartadas, ['/falsa/foto.jpg']);
    expect(enviados, isEmpty);
  });
}
