import 'dart:convert';

import 'package:campo/core/adjuntos/adjuntos_repository.dart';
import 'package:campo/core/adjuntos/captura.dart';
import 'package:campo/core/cola/cola_salida_repository.dart';
import 'package:campo/core/datos_campo/asignacion_campo.dart';
import 'package:campo/core/db/app_database.dart';
import 'package:campo/core/providers.dart';
import 'package:campo/features/items/campos_formulario.dart';
import 'package:campo/features/viajes/viaje_form_page.dart';
import 'package:campo/features/viajes/viaje_providers.dart';
import 'package:campo/features/viajes/viaje_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _CapturaFalsa extends CapturaAdjuntos {
  @override
  Future<String?> foto() async => '/falsa/foto.jpg';
  @override
  Future<String?> firma(BuildContext context, {required String titulo}) async =>
      titulo == 'Su firma' ? '/falsa/conductor.png' : '/falsa/firma.png';
  @override
  Future<void> descartar(String? ruta) async {}
}

const asignacion = AsignacionCampo(
  operadorId: 'vol-1',
  obraId: 'o1',
  obraNombre: 'Obra Prueba',
  equipoId: 'eq-vol',
  equipoCodigo: 'VOL-01',
  equipoDescripcion: 'INTERNATIONAL',
  unidad: 'km',
  lecturaAnterior: null,
  maxHoras: 24,
);

void main() {
  late AppDatabase db;
  late ColaSalidaRepository cola;
  late AdjuntosRepository adjuntos;
  SalidaViaje? resultado;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    cola = ColaSalidaRepository(db);
    adjuntos = AdjuntosRepository(db);
    resultado = null;
  });
  tearDown(() => db.close());

  Future<void> abrir(WidgetTester tester, {List<CampoFormulario> campos = const []}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        viajeRepositoryProvider.overrideWithValue(
          ViajeRepository(cola: cola, vaciarCola: () async => throw Exception('sin señal'), adjuntos: adjuntos),
        ),
        capturaAdjuntosProvider.overrideWithValue(_CapturaFalsa()),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                resultado = await Navigator.of(context).push<SalidaViaje>(MaterialPageRoute(
                  builder: (_) => ViajeFormPage(
                    asignacion: asignacion,
                    materiales: const [Opcion(3, 'Zahorra')],
                    canteras: const ['Obra', 'Arroyo Hondo'],
                    campos: campos,
                  ),
                ));
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
  }

  String error(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('error'))).data ?? '';

  testWidgets('no guarda sin los datos obligatorios y dice cuál falta', (tester) async {
    await abrir(tester);
    final guardar = tester.getTopLeft(find.byKey(const Key('guardar')));
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pump();
    expect(error(tester), 'Elija el material.');
    // El mensaje no mueve el botón (docs/guia-ui.md).
    expect(tester.getTopLeft(find.byKey(const Key('guardar'))), guardar);

    await tester.tap(find.byKey(const Key('material')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zahorra').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pump();
    expect(error(tester), 'Escriba los m³ del viaje.');

    await tester.enterText(find.byKey(const Key('m3')), '7,5');
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pump();
    expect(error(tester), 'Escriba quién recibe.');

    await tester.enterText(find.byKey(const Key('receptor')), 'Pedro');
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pump();
    expect(error(tester), 'Falta la firma de quien recibe.');
    expect(await cola.pendientes(), isEmpty);
  });

  testWidgets('ítem obligatorio vacío: no envía el viaje y dice cuál falta', (tester) async {
    await abrir(tester, campos: const [
      CampoFormulario(id: 'i1', etiqueta: 'Peaje', tipo: TipoCampo.siNo, obligatorio: true),
    ]);
    await tester.tap(find.byKey(const Key('material')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zahorra').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('m3')), '7,5');
    await tester.enterText(find.byKey(const Key('receptor')), 'Pedro');
    for (var toque = 0; toque < 2; toque++) {
      await tester.tap(find.byKey(const Key('guardar')));
      await tester.pumpAndSettle();
      expect(error(tester), 'Falta responder: Peaje.');
    }
    expect(find.text('Falta responder').hitTestable(), findsOneWidget);
    expect(await cola.pendientes(), isEmpty);
    // A medias sí se puede dejar en el celular.
    await tester.tap(find.byKey(const Key('borrador')));
    await tester.pumpAndSettle();
    expect(resultado, SalidaViaje.borrador);
  });

  testWidgets('con firma guarda en la cola y vuelve', (tester) async {
    await abrir(tester);
    await tester.tap(find.byKey(const Key('material')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zahorra').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('m3')), '7,5');
    await tester.ensureVisible(find.text('Arroyo Hondo'));
    await tester.tap(find.text('Arroyo Hondo'));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('recibo-viaje')), '2040');
    await tester.enterText(find.byKey(const Key('receptor')), 'Pedro');
    await tester.ensureVisible(find.byKey(const Key('firmar')));
    await tester.tap(find.byKey(const Key('firmar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pump();
    expect(error(tester), 'Falta su firma.');
    await tester.ensureVisible(find.byKey(const Key('firmar-propia')));
    await tester.tap(find.byKey(const Key('firmar-propia')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pumpAndSettle();

    expect(resultado, SalidaViaje.enviado);
    final fila = (await cola.pendientes()).single;
    final p = jsonDecode(fila.payload) as Map<String, dynamic>;
    expect(p['m3'], 7.5);
    expect(p['material_id'], 3);
    expect(p['cantera'], 'Arroyo Hondo');
    expect(p['recibo'], '2040');
    expect(p['obra_id'], 'o1');
    final adj = await db.select(db.adjuntosPendientes).get();
    expect({for (final a in adj) '${a.categoria} ${a.orden}': a.ruta},
        {'firma 1': '/falsa/firma.png', 'firma 2': '/falsa/conductor.png'});
  });

  testWidgets('Guardar y seguir deja el cargue en el celular sin enviarlo', (tester) async {
    await abrir(tester);
    await tester.tap(find.byKey(const Key('borrador')));
    await tester.pump();
    expect(error(tester), 'Elija el material.');
    await tester.tap(find.byKey(const Key('material')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zahorra').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('m3')), '7');
    await tester.tap(find.byKey(const Key('borrador')));
    await tester.pumpAndSettle();
    expect(resultado, SalidaViaje.borrador);
    expect(await cola.pendientes(), isEmpty);
    expect((await cola.borradorDe(ViajeRepository.tipo)), isNotNull);
  });
}
