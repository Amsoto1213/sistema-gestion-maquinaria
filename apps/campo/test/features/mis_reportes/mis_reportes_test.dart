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
