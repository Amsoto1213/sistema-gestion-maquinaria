import 'package:campo/core/cola/cola_salida_repository.dart';
import 'package:campo/core/datos_campo/datos_campo_repository.dart';
import 'package:campo/core/db/app_database.dart';
import 'package:campo/core/providers.dart';
import 'package:campo/features/preoperacional/preoperacional_page.dart';
import 'package:campo/features/preoperacional/preoperacional_providers.dart';
import 'package:campo/features/preoperacional/preoperacional_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// `datos_campo` sin red: devuelve lo que se le pase.
class _DatosFijos implements DatosCampoRepository {
  _DatosFijos(this.datos);
  final Map<String, dynamic> datos;
  @override
  Future<Map<String, dynamic>?> obtener() async => datos;
  @override
  Future<Map<String, dynamic>?> leerCache() async => datos;
  @override
  Future<Map<String, dynamic>> refrescar() async => datos;
  @override
  Future<void> guardarEnCache(Map<String, dynamic> datos) async {}
  @override
  Future<void> limpiarCache() async {}
}

Map<String, dynamic> datosCon(int nItems) => {
      'perfil': {'id': 'op-1', 'rol': 'operador', 'nombre': 'Fredy'},
      'asignacion': {
        'obra': {'id': 'o1', 'nombre': 'Obra Prueba'},
        'equipo': {'id': 'eq-1', 'codigo': 'EXC-1', 'unidad': 'h', 'ultima_lectura': 1000},
      },
      'plantilla': {
        'id': 'pl-1',
        'titulo': 'EXCAVADORAS',
        'codigo_formato': 'FT-SST-001-EX',
        'version': 2,
        'items': [
          for (var i = 1; i <= nItems; i++)
            {
              'id': 'i$i',
              'numero': i,
              'seccion': 'SECCIÓN ${(i - 1) ~/ 10 + 1}',
              'seccion_orden': (i - 1) ~/ 10 + 1,
              'texto': 'Ítem número $i del formato',
              'critico': i == 2,
            },
        ],
      },
      'parametros': {'exigir_preoperacional': true},
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // connectivity_plus sin plataforma: un stream que no emite.
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(onListen: (args, sink) {}),
    );
  });

  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> abrir(WidgetTester tester, Map<String, dynamic> datos) async {
    final cola = ColaSalidaRepository(db);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        datosCampoRepositoryProvider.overrideWithValue(_DatosFijos(datos)),
        preoperacionalRepositoryProvider.overrideWithValue(PreoperacionalRepository(
          cola: cola,
          vaciarCola: () async => throw Exception('sin señal'),
          consultarRemoto: (f, e) async => throw Exception('sin señal'),
        )),
      ],
      child: const MaterialApp(home: PreoperacionalPage()),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('sin señal: Todo bueno, un crítico en M, NO APTO y queda guardado', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 720)); // gama baja
    await abrir(tester, datosCon(12));

    expect(find.textContaining('FT-SST-001-EX'), findsOneWidget);
    expect(find.text('INCOMPLETO'), findsOneWidget);

    await tester.tap(find.text('Todo bueno').first);
    await tester.pump();
    // El ítem 2 (crítico) en M.
    final mDelItem2 = find.descendant(
      of: find.ancestor(of: find.textContaining('Ítem número 2 '), matching: find.byType(Card)),
      matching: find.widgetWithText(ChoiceChip, 'M'),
    );
    await tester.ensureVisible(mDelItem2);
    await tester.pumpAndSettle();
    await tester.tap(mDelItem2);
    await tester.pump();
    final lista = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('Todo bueno'), 300, scrollable: lista);
    await tester.tap(find.text('Todo bueno'));
    await tester.pump();
    expect(find.text('NO APTO'), findsOneWidget);

    await tester.tap(find.text('Enviar'));
    await tester.pump();
    expect(find.textContaining('qué pasa en el ítem 2'), findsOneWidget);

    await tester.scrollUntilVisible(
        find.widgetWithText(TextField, '¿Qué está mal? (obligatorio)'), -300,
        scrollable: lista);
    await tester.enterText(find.widgetWithText(TextField, '¿Qué está mal? (obligatorio)'), 'No frena');
    await tester.tap(find.text('Enviar'));
    await tester.pumpAndSettle();
    expect(find.text('El equipo queda NO APTO'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Enviar').last);
    await tester.pumpAndSettle();

    expect(find.textContaining('NO opere este equipo'), findsOneWidget);
    expect(find.textContaining('Se enviará cuando haya señal'), findsOneWidget);
    expect(await ColaSalidaRepository(db).deTipo('preoperacional'), hasLength(1));
  });

  testWidgets('la plantilla más larga (60 ítems) se pinta sin desbordes', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    await abrir(tester, datosCon(60));
    await tester.fling(find.byType(ListView), const Offset(0, -20000), 3000);
    await tester.pumpAndSettle();
    expect(find.textContaining('Ítem número 60'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
