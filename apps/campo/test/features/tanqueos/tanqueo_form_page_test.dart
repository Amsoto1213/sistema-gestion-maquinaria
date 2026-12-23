import 'dart:async';
import 'dart:convert';

import 'package:campo/core/adjuntos/adjuntos_repository.dart';
import 'package:campo/core/adjuntos/captura.dart';
import 'package:campo/core/cola/cola_salida_repository.dart';
import 'package:campo/core/cola/espera_envio.dart';
import 'package:campo/core/db/app_database.dart';
import 'package:campo/core/providers.dart';
import 'package:campo/features/items/campos_formulario.dart';
import 'package:campo/features/tanqueos/datos_combustible.dart';
import 'package:campo/features/tanqueos/tanqueo_form_page.dart';
import 'package:campo/features/tanqueos/tanqueo_providers.dart';
import 'package:campo/features/tanqueos/tanqueo_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _CapturaFalsa extends CapturaAdjuntos {
  @override
  Future<String?> foto() async => '/falsa/foto.jpg';
  @override
  Future<String?> firma(BuildContext context, {required String titulo}) async => '/falsa/firma.png';
  @override
  Future<void> descartar(String? ruta) async {}
}

const mayor = EquipoTanqueo(
  id: 'e1', codigo: 'EXC-1', tipo: 'EXCAVADORA', esMenor: false, placa: null, unidad: 'h',
  ultimaLectura: 1000, operadorId: 'op-1', operadorNombre: 'Fredy', obraId: 'o1');
const rana = EquipoTanqueo(
  id: 'e3', codigo: 'RAN-01', tipo: 'RANA', esMenor: true, placa: null, unidad: 'ninguna',
  ultimaLectura: null, operadorId: null, operadorNombre: null, obraId: null);

void main() {
  late AppDatabase db;
  late ColaSalidaRepository cola;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    cola = ColaSalidaRepository(db);
  });
  tearDown(() => db.close());

  Future<void> abrir(WidgetTester tester, EquipoTanqueo e, {List<CampoFormulario> campos = const [], List<ObraBodega> obras = const [], Future<void> Function()? vaciar}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        tanqueoRepositoryProvider.overrideWithValue(TanqueoRepository(
            cola: cola, vaciarCola: vaciar ?? () async => throw Exception('sin señal'), adjuntos: AdjuntosRepository(db))),
        capturaAdjuntosProvider.overrideWithValue(_CapturaFalsa()),
      ],
      child: MaterialApp(home: TanqueoFormPage(equipo: e, despachadoPor: 'comb-1', campos: campos, obras: obras)),
    ));
  }

  Future<void> firmarPropia(WidgetTester tester) async {
    await tester.scrollUntilVisible(find.byKey(const Key('firmar-propia')), 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.byKey(const Key('firmar-propia')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('firmar-propia')));
  }

  /// La firma queda abajo en la lista: se baja hasta verla, como en el celular.
  Future<void> firmar(WidgetTester tester) async {
    await tester.scrollUntilVisible(find.byKey(const Key('firmar')), 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.byKey(const Key('firmar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('firmar')));
    await tester.pumpAndSettle();
    await firmarPropia(tester);
  }

  String error(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('error'))).data ?? '';

  testWidgets('equipo mayor: exige horómetro y galones; prellena el operador', (tester) async {
    await abrir(tester, mayor);
    expect(find.text('Fredy'), findsOneWidget);
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pump();
    expect(error(tester), 'Escriba el horómetro actual.');
    await tester.enterText(find.byKey(const Key('lectura')), '1008,5');
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pump();
    expect(error(tester), 'Escriba los galones.');
    await tester.enterText(find.byKey(const Key('galones')), '35,5');
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pump();
    expect(error(tester), 'Escriba el precio del galón.');
    await tester.enterText(find.byKey(const Key('precio')), '10880');
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pump();
    expect(error(tester), 'Escriba la ciudad del combustible.');
    await tester.enterText(find.byKey(const Key('ciudad')), ' Mahates ');
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pump();
    expect(error(tester), 'Falta la firma de quien recibe.');
    await firmar(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pumpAndSettle();
    final p = jsonDecode((await cola.pendientes()).single.payload) as Map<String, dynamic>;
    expect(p['lectura'], 1008.5);
    expect(p['galones'], 35.5);
    expect(p['entregado_a_id'], 'op-1');
    expect(p['precio_galon'], 10880);
    expect(p['ciudad'], 'Mahates');
    expect(find.textContaining('pagó'), findsNothing, reason: 'quién pagó lo pone la administradora');
    expect(p.containsKey('pagado_hyn'), isFalse);
  });

  testWidgets('ítem obligatorio sin responder: no guarda, lleva hasta él y luego sale con un toque', (tester) async {
    await abrir(tester, rana, campos: const [
      CampoFormulario(id: 'i1', etiqueta: 'Bomba', tipo: TipoCampo.texto, obligatorio: true),
      CampoFormulario(id: 'i2', etiqueta: 'Factura', tipo: TipoCampo.numero),
    ]);
    await tester.enterText(find.byKey(const Key('galones')), '2');
    await tester.enterText(find.byKey(const Key('precio')), '15000');
    await tester.enterText(find.byKey(const Key('ciudad')), 'Cartagena');
    await tester.scrollUntilVisible(find.byKey(const Key('item-i2')), 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('item-i2')), '140');
    await tester.pumpAndSettle();
    expect(find.text('140'), findsOneWidget);
    expect(find.text('Falta responder'), findsNothing);
    await tester.scrollUntilVisible(find.byKey(const Key('recibe')), 200, scrollable: find.byType(Scrollable).first);
    await tester.enterText(find.byKey(const Key('recibe')), 'Pedro');
    await firmar(tester);
    await tester.pumpAndSettle();
    final boton = tester.getTopLeft(find.byKey(const Key('guardar')));
    for (var toque = 0; toque < 2; toque++) {
      await tester.tap(find.byKey(const Key('guardar')));
      await tester.pumpAndSettle();
      expect(error(tester), 'Falta responder: Bomba.');
      expect(await cola.pendientes(), isEmpty);
    }
    expect(find.text('Falta responder').hitTestable(), findsOneWidget);
    expect(find.byKey(const Key('item-i1')).hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(find.byKey(const Key('guardar'))), boton);
    await tester.enterText(find.byKey(const Key('item-i1')), 'Mahates');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pumpAndSettle();
    final p = jsonDecode((await cola.pendientes()).single.payload) as Map<String, dynamic>;
    expect(p['datos_extra'], {'i1': 'Mahates', 'i2': 140});
  });

  const obras = [(id: 'o1', nombre: 'Mahates'), (id: 'o2', nombre: 'San Jacinto')];

  testWidgets('bodega: sin obra no guarda; se escoge y viaja', (tester) async {
    await abrir(tester, const EquipoTanqueo.bodega(obraId: null), obras: obras);
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pump();
    expect(find.text('Escoja la obra.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('obra-bodega')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('San Jacinto').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('galones')), '40');
    await tester.enterText(find.byKey(const Key('precio')), '11170');
    await tester.enterText(find.byKey(const Key('ciudad')), 'Cartagena');
    await tester.enterText(find.byKey(const Key('recibe')), 'Antonio');
    await firmar(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pumpAndSettle();
    final p = jsonDecode((await cola.pendientes()).single.payload) as Map<String, dynamic>;
    expect(p['equipo_id'], isNull);
    expect(p['obra_id'], 'o2');
  });

  testWidgets('con máquina no se pregunta la obra', (tester) async {
    await abrir(tester, mayor, obras: obras);
    expect(find.byKey(const Key('obra-bodega')), findsNothing);
  });

  testWidgets('bodega: sin horómetro, sin máquina y propone la obra del encargado', (tester) async {
    await abrir(tester, const EquipoTanqueo.bodega(obraId: 'o1'), obras: obras);
    expect(find.text('Mahates'), findsOneWidget);
    expect(find.text('Tanqueo · Bodega'), findsOneWidget);
    expect(find.byKey(const Key('lectura')), findsNothing);
    await tester.enterText(find.byKey(const Key('galones')), '40');
    await tester.enterText(find.byKey(const Key('precio')), '11170');
    await tester.enterText(find.byKey(const Key('ciudad')), 'Cartagena');
    await tester.enterText(find.byKey(const Key('recibe')), 'Antonio');
    await firmar(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pumpAndSettle();
    final p = jsonDecode((await cola.pendientes()).single.payload) as Map<String, dynamic>;
    expect(p['equipo_id'], isNull);
    expect(p['obra_id'], 'o1');
    expect(p['lectura'], isNull);
    expect(p['entregado_a_nombre'], 'Antonio');
  });

  testWidgets('horómetro dañado: guarda sin lectura (el servidor lo deja a revisar)', (tester) async {
    await abrir(tester, mayor);
    await tester.tap(find.byKey(const Key('lectura-danada')));
    await tester.pump();
    expect(find.byKey(const Key('lectura')), findsNothing);
    await tester.enterText(find.byKey(const Key('galones')), '20');
    await tester.enterText(find.byKey(const Key('precio')), '10880');
    await tester.enterText(find.byKey(const Key('ciudad')), 'Cartagena');
    await firmar(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pumpAndSettle();
    final p = jsonDecode((await cola.pendientes()).single.payload) as Map<String, dynamic>;
    expect(p['lectura'], isNull);
    expect(p['galones'], 20);
  });

  testWidgets('equipo menor sin horómetro: no pide lectura', (tester) async {
    await abrir(tester, rana);
    expect(find.byKey(const Key('lectura')), findsNothing);
    await tester.enterText(find.byKey(const Key('galones')), '2');
    await tester.enterText(find.byKey(const Key('precio')), '15990');
    await tester.enterText(find.byKey(const Key('ciudad')), 'Cartagena');
    await tester.enterText(find.byKey(const Key('recibe')), 'Almacén');
    await tester.tap(find.byKey(const Key('sin-firma')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pump();
    expect(error(tester), 'Falta su firma.');
    await firmarPropia(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pumpAndSettle();
    final adj = await db.select(db.adjuntosPendientes).get();
    expect(adj.single.orden, TanqueoRepository.ordenEncargado, reason: 'sin quien recibe, la del encargado no toma su lugar');
    final p = jsonDecode((await cola.pendientes()).single.payload) as Map<String, dynamic>;
    expect(p['lectura'], isNull);
    expect(p['equipo_id'], 'e3');
    expect(p['entregado_a_nombre'], contains('Almacén'));
  });

  testWidgets('precio del galón: muestra el valor y lo guarda con el recibo', (tester) async {
    await abrir(tester, mayor);
    await tester.enterText(find.byKey(const Key('lectura')), '9515');
    await tester.enterText(find.byKey(const Key('galones')), '55,147');
    await tester.enterText(find.byKey(const Key('precio')), '10880');
    await tester.enterText(find.byKey(const Key('ciudad')), 'Cartagena');
    await tester.pump();
    expect(find.text('Valor total: \$599.999 (galones × precio)'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('recibo')), '140');
    await firmar(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pumpAndSettle();
    final p = jsonDecode((await cola.pendientes()).single.payload) as Map<String, dynamic>;
    expect(p['galones'], 55.147);
    expect(p['precio_galon'], 10880);
    expect(p['valor_cop'], 599999);
    expect(p['recibo'], '140');
  });

  testWidgets('red lenta: un toque basta, el botón no se apaga y no se duplica', (tester) async {
    await abrir(tester, rana, vaciar: () => Completer<void>().future); // la red nunca contesta
    await tester.enterText(find.byKey(const Key('galones')), '2');
    await tester.enterText(find.byKey(const Key('precio')), '15000');
    await tester.enterText(find.byKey(const Key('ciudad')), 'Cartagena');
    await tester.enterText(find.byKey(const Key('recibe')), 'Pedro');
    await firmar(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Guardando…'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('guardar'))).onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pump(topeEsperaEnvio);
    await tester.pumpAndSettle();
    expect(find.byType(TanqueoFormPage), findsNothing);
    expect(await cola.pendientes(), hasLength(1));
  });
}
