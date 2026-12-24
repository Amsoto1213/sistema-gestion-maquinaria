import 'package:campo/core/adjuntos/adjuntos_repository.dart';
import 'package:campo/core/cola/cola_salida_repository.dart';
import 'package:campo/core/db/app_database.dart';
import 'package:campo/features/control_diario/reporte_diario_repository.dart';
import 'package:campo/features/mis_reportes/mi_reporte.dart';
import 'package:campo/features/mis_reportes/mis_reportes_page.dart';
import 'package:campo/features/mis_reportes/mis_reportes_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _control = {
  'tipo': 'control_diario', 'client_id': 'c1', 'fecha': '2026-12-20', 'equipo': 'EXC-02', 'unidad': 'h', 'obra': 'Mahates',
  'recibo': 'H-0012', 'estado': 'enviado', 'nota_correccion': null, 'lectura_inicial': 1000, 'lectura_final': 1008.5,
  'trabajado': 8.5, 'hubo_standby': false, 'hecho_en_oficina': false,
};
final _viaje = {
  'tipo': 'viaje', 'client_id': 'v1', 'fecha': '2026-12-19', 'equipo': 'VC-01', 'estado': 'a_revisar',
  'nota_correccion': 'eran 7', 'm3': 14, 'material': 'Arena',
};
final _tanqueo = {
  'tipo': 'tanqueo', 'client_id': 't1', 'fecha': '2026-12-18', 'equipo': null, 'estado': 'anulado', 'galones': 20.5,
  'valor_cop': 228985, 'combustible': 'ACPM',
};

void main() {
  late AppDatabase db;
  late ColaSalidaRepository cola;
  late List<(TipoReporte, String, String)> pedidos;
  List<dynamic> Function() servidor = () => [];
  String? persona;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    cola = ColaSalidaRepository(db);
    pedidos = [];
    persona = 'p1';
    servidor = () => [_control, _viaje, _tanqueo, {'tipo': 'nuevo', 'client_id': 'x', 'fecha': '2026-12-01'}];
  });
  tearDown(() => db.close());

  MisReportesRepository repo({Object? falla}) => MisReportesRepository(
        db,
        cola,
        quien: () => persona,
        traer: () async => servidor(),
        enviarPedido: (tipo, id, nota) async {
          if (falla != null) throw falla;
          pedidos.add((tipo, id, nota));
        },
      );

  test('trae los del servidor, dice su estado y salta el tipo que no conoce', () async {
    final r = await repo().obtener();
    expect(r.sinSenal, isFalse);
    expect(r.reportes.map((x) => (x.clientId, x.estado, x.resumen)), [
      ('c1', EstadoMiReporte.enviado, '8,5 h'),
      ('v1', EstadoMiReporte.correccionPedida, '14 m³ · Arena'),
      ('t1', EstadoMiReporte.anulado, '20,5 gal'),
    ]);
    expect(r.reportes.map((x) => x.puedePedir), [true, false, false]);
    expect(r.reportes.last.equipo, 'Bodega');
    expect(r.reportes.last.detalle, contains(('Valor total', r'$228.985')));
  });

  test('sin señal muestra lo guardado, y lo que no ha salido del celular va primero', () async {
    await repo().obtener();
    await cola.encolar(
      clientId: 'local', tipo: 'reporte_diario', payloadJson: '{"lectura_final": 1016}', capturadoEn: DateTime.utc(2026, 12, 21, 15),
    );
    await cola.encolar(clientId: 'c1', tipo: 'reporte_diario', payloadJson: '{}', capturadoEn: DateTime.utc(2026, 12, 20, 15));
    await cola.encolar(clientId: 'f', tipo: 'firma_obra', payloadJson: '{}', capturadoEn: DateTime.utc(2026, 12, 20, 15));
    servidor = () => throw Exception('sin red');
    final r = await repo().obtener();
    expect(r.sinSenal, isTrue);
    expect(r.reportes.map((x) => x.clientId), ['local', 'c1', 'v1', 't1']);
    expect(r.reportes.first.puedePedir, isFalse);
    expect(r.reportes.first.resumen, 'Final 1016');
  });

  test('dice qué firma falta, y la hecha en el celular cuenta aunque no haya salido', () async {
    Map<String, dynamic> con(String id, bool operario, bool obra) => {
          ..._control, 'client_id': id,
          'firmas': [
            {'orden': 1, 'firmado': operario, 'nombre': null, 'adjunto_id': operario ? 'a1' : null},
            {'orden': 2, 'firmado': obra, 'nombre': obra ? 'Ing. Prueba' : null, 'adjunto_id': null},
          ],
        };
    servidor = () => [con('ok', true, true), con('obra', true, false), con('aqui', true, false), con('nada', false, false), _viaje];
    await cola.encolar(
      clientId: 'fo', tipo: 'firma_obra', payloadJson: '{"reportes": ["aqui"]}', capturadoEn: DateTime.utc(2026, 12, 20, 15),
    );
    await cola.encolar(clientId: 'local', tipo: 'viaje_material', payloadJson: '{"m3": 7}', capturadoEn: DateTime.utc(2026, 12, 21, 15));
    await AdjuntosRepository(db).registrar('local', const [
      NuevoAdjunto(entidad: 'viaje_material', entidadClientId: 'local', categoria: 'firma', ruta: '/x.png', mime: 'image/png', orden: 2),
    ]);
    final r = (await repo().obtener()).reportes;
    expect({for (final x in r) x.clientId: x.textoFirmas}, {
      'local': 'Falta la firma de quien recibe',
      'ok': 'Firmado',
      'obra': 'Falta la firma de la obra',
      'aqui': 'Firmado',
      'nada': 'Falta su firma y la firma de la obra',
      // Guardado antes de que el servidor mandara las firmas: no se inventa.
      'v1': '',
    });
    expect(r.firstWhere((x) => x.clientId == 'ok').firmas.map((f) => (f.adjuntoId, f.nombre)), [('a1', null), (null, 'Ing. Prueba')]);
    expect(r.first.firmas.last.ruta, '/x.png');
    final anulado = MiReporte.desde({...con('x', false, false), 'estado': 'anulado'})!;
    expect((anulado.sinFirma, anulado.textoFirmas), (false, ''));
  });

  testWidgets('filtra los que no tienen firma y al abrirlo dice cuál falta', (tester) async {
    MiReporte reporte(String id, String equipo, bool obra) => MiReporte.desde({
          ..._control, 'client_id': id, 'equipo': equipo,
          'firmas': [
            {'orden': 1, 'firmado': true, 'adjunto_id': 'a1'},
            {'orden': 2, 'firmado': obra, 'nombre': obra ? 'Ing. Prueba' : null},
          ],
        })!;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        misReportesRepositoryProvider.overrideWithValue(_RepoFalso(db, cola, [reporte('a', 'EXC-01', true), reporte('b', 'EXC-02', false)])),
        urlFirmaProvider.overrideWith((ref, id) => throw Exception('sin red')),
      ],
      child: const MaterialApp(home: MisReportesPage()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Sin firma (1)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ver-sin-firma')));
    await tester.pumpAndSettle();
    expect(find.text('Control diario · EXC-01'), findsNothing);
    await tester.tap(find.text('Control diario · EXC-02'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('firma-2')), 100);
    expect(find.descendant(of: find.byKey(const Key('firma-2')), matching: find.text('Sin firma')), findsOneWidget);
    expect(find.text('Firmado. Conéctese para ver la firma.'), findsOneWidget);
  });

  test('si cambió la persona mientras llegaba, no se guarda', () async {
    servidor = () {
      persona = 'otra';
      return [_control];
    };
    expect((await repo().obtener()).reportes, isEmpty);
  });

  test('pedir corrección: nota corta, rechazo del servidor y sin señal', () async {
    final r = MiReporte.desde(_control)!;
    expect(await repo().pedirCorreccion(r, ' no '), 'Escriba qué hay que corregir.');
    expect(await repo().pedirCorreccion(r, ' La final era 1007 '), isNull);
    expect(pedidos, [(TipoReporte.controlDiario, 'c1', 'La final era 1007')]);
    expect(await repo(falla: const CorreccionRechazada('Ese reporte está anulado')).pedirCorreccion(r, 'otra cosa'), 'Ese reporte está anulado');
    expect(await repo(falla: Exception('red')).pedirCorreccion(r, 'otra cosa'), 'Sin señal. Inténtelo cuando tenga señal.');
  });

  testWidgets('abre uno de otro día, pide corrección y la lista lo dice', (tester) async {
    final falso = _RepoFalso(db, cola, [MiReporte.desde(_control)!]);
    await tester.pumpWidget(ProviderScope(
      overrides: [misReportesRepositoryProvider.overrideWithValue(falso)],
      child: const MaterialApp(home: MisReportesPage()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Control diario · EXC-02'));
    await tester.pumpAndSettle();
    expect(find.text('H-0012'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pedir-correccion')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'La final era 1007');
    await tester.tap(find.text('Enviar pedido'));
    await tester.pumpAndSettle();
    expect(falso.notas, ['La final era 1007']);
    expect(find.byType(MisReportesPage), findsOneWidget);
    expect(find.textContaining('Pidió corrección', findRichText: true), findsOneWidget);
  });
}

class _RepoFalso extends MisReportesRepository {
  _RepoFalso(super.db, super.cola, this.lista)
      : super(quien: () => 'p', traer: () async => const [], enviarPedido: (_, _, _) async {});

  List<MiReporte> lista;
  final notas = <String>[];

  @override
  Future<({List<MiReporte> reportes, bool sinSenal})> obtener() async => (reportes: lista, sinSenal: false);

  @override
  Future<String?> pedirCorreccion(MiReporte r, String nota) async {
    notas.add(nota);
    lista = [MiReporte.desde({..._control, 'estado': 'a_revisar', 'nota_correccion': nota})!];
    return null;
  }
}
