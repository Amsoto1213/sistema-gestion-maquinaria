import 'dart:async';
import 'dart:convert';

import 'package:campo/core/adjuntos/adjuntos_repository.dart';
import 'package:campo/core/adjuntos/captura.dart';
import 'package:campo/core/cola/cola_salida_repository.dart';
import 'package:campo/core/datos_campo/datos_campo_repository.dart';
import 'package:campo/core/db/app_database.dart';
import 'package:campo/core/providers.dart';
import 'package:campo/features/control_diario/control_diario_page.dart';
import 'package:campo/features/control_diario/control_diario_providers.dart';
import 'package:campo/features/control_diario/reporte_diario_repository.dart';
import 'package:campo/features/firma_obra/firma_obra_providers.dart';
import 'package:campo/features/firma_obra/firma_obra_repository.dart';
import 'package:campo/features/preoperacional/preoperacional_providers.dart';
import 'package:campo/features/preoperacional/preoperacional_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _CapturaFalsa extends CapturaAdjuntos {
  int firmas = 0;
  final descartadas = <String>[];
  @override
  Future<String?> firma(BuildContext context, {required String titulo}) async => '/f${++firmas}.png';
  @override
  Future<void> descartar(String? ruta) async {
    if (ruta != null) descartadas.add(ruta);
  }
}

class _DatosFalsos implements DatosCampoRepository {
  _DatosFalsos(this.datos);
  final Map<String, dynamic> datos;
  @override
  Future<Map<String, dynamic>?> obtener() async => datos;
  @override
  Future<Map<String, dynamic>?> leerCache() async => datos;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _PreopFalso implements PreoperacionalRepository {
  @override
  Future<PreoperacionalDeHoy?> deHoy(String equipoId) async => null;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late AppDatabase db;
  late ColaSalidaRepository cola;
  late AdjuntosRepository adjuntos;
  late _CapturaFalsa captura;
  late Map<String, dynamic> datos;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    cola = ColaSalidaRepository(db);
    adjuntos = AdjuntosRepository(db);
    captura = _CapturaFalsa();
    datos = {
      'perfil': {'id': 'op-1', 'rol': 'operador'},
      'asignacion': {
        'obra': {'id': 'o1', 'nombre': 'Obra Prueba'},
        'equipo': {'id': 'eq-1', 'codigo': 'EXC-1', 'unidad': 'h', 'ultima_lectura': 1000},
      },
    };
  });
  tearDown(() => db.close());

  Future<void> abrir(WidgetTester tester, {Future<void> Function()? enviarFirma}) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity_status'), (_) async => null);
    Future<void> sinSenal() async => throw Exception('sin señal');
    await tester.pumpWidget(ProviderScope(
      overrides: [
        colaSalidaRepositoryProvider.overrideWithValue(cola),
        datosCampoRepositoryProvider.overrideWithValue(_DatosFalsos(datos)),
        preoperacionalRepositoryProvider.overrideWithValue(_PreopFalso()),
        capturaAdjuntosProvider.overrideWithValue(captura),
        reporteDiarioRepositoryProvider.overrideWithValue(ReporteDiarioRepository(
          cola: cola,
          adjuntos: adjuntos,
          vaciarCola: sinSenal,
          consultarRemoto: (_) async => throw Exception('sin señal'),
        )),
        firmaObraRepositoryProvider.overrideWithValue(FirmaObraRepository(
          cola: cola,
          adjuntos: adjuntos,
          vaciarCola: enviarFirma ?? sinSenal,
          leerDatos: () async => datos,
          copiar: (r) async => '$r-copia',
        )),
      ],
      child: const MaterialApp(home: ControlDiarioPage()),
    ));
    await tester.pumpAndSettle();
  }

  final lectura = find.widgetWithText(TextField, 'Horómetro final');
  final enviar = find.widgetWithText(FilledButton, 'Enviar');

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> firmaLaObra(WidgetTester tester) async {
    await tester.enterText(find.byKey(const Key('representante-nombre')), 'Ing. Mejía');
    await tester.enterText(find.byKey(const Key('representante-cedula')), '123');
    await tocar(tester, find.byKey(const Key('firmar-representante')));
  }

  testWidgets('ítem obligatorio vacío: no deja firmar ni enviar hasta responderlo', (tester) async {
    datos['campos_formulario'] = [
      {'id': 'i1', 'formulario': 'control_diario', 'etiqueta': 'Tramo', 'tipo': 'texto', 'obligatorio': true},
    ];
    await abrir(tester);
    await tester.enterText(lectura, '1008,5');
    for (final b in [enviar, enviar, find.byKey(const Key('firmar-operario'))]) {
      await tocar(tester, b);
      expect(find.text('Falta responder: Tramo.'), findsOneWidget);
      expect(find.text('Falta responder'), findsOneWidget);
    }
    expect(await cola.pendientes(), isEmpty);
    expect(captura.firmas, 0);
    await tester.enterText(find.byKey(const Key('item-i1')), 'K2');
    await tocar(tester, find.byKey(const Key('sin-representante')));
    await tocar(tester, find.byKey(const Key('firmar-operario')));
    await tocar(tester, enviar);
    final fila = (await cola.deTipo('reporte_diario')).single;
    expect((jsonDecode(fila.payload) as Map)['datos_extra'], {'i1': 'K2'});
  });

  testWidgets('firman el operario y el representante, y el reporte sale con las dos', (tester) async {
    await abrir(tester);
    await tester.enterText(lectura, '1008,5');
    await tocar(tester, enviar);
    expect(find.text('Falta su firma.'), findsOneWidget);
    await tocar(tester, find.byKey(const Key('firmar-operario')));
    await tocar(tester, enviar);
    expect(find.text('Falta la firma del representante de la obra.'), findsOneWidget);

    await tocar(tester, find.byKey(const Key('firmar-obra')));
    expect(find.text('Horómetro final: 1008,5'), findsOneWidget);
    await tocar(tester, find.byKey(const Key('firmar-representante')));
    expect(find.text('Escriba el nombre de quien firma.'), findsOneWidget);
    await firmaLaObra(tester);
    expect(find.text('Ing. Mejía'), findsOneWidget);
    await tocar(tester, enviar);

    final fila = (await cola.deTipo('reporte_diario')).single;
    final p = jsonDecode(fila.payload) as Map<String, dynamic>;
    expect(p['representante_nombre'], 'Ing. Mejía');
    expect(p['representante_cedula'], '123');
    expect(p['representante_firmado_en'], p['capturado_en']);
    expect({for (final a in await adjuntos.todos()) a.orden: a.ruta}, {1: '/f1.png', 2: '/f2.png'});
    expect(find.byKey(const Key('abrir-sin-firma')), findsNothing);
  });

  testWidgets('standby es solo Sí o No: la obra lo ve y viaja sin horas', (tester) async {
    await abrir(tester);
    await tester.enterText(lectura, '1008');
    await tocar(tester, find.descendant(of: find.byKey(const Key('standby')), matching: find.text('Sí')));
    expect(find.text('Horas de standby'), findsNothing);
    await tocar(tester, find.byKey(const Key('firmar-operario')));
    await tocar(tester, find.byKey(const Key('firmar-obra')));
    expect(find.text('Standby: Sí'), findsOneWidget);
    await firmaLaObra(tester);
    await tocar(tester, enviar);
    final p = jsonDecode((await cola.deTipo('reporte_diario')).single.payload) as Map<String, dynamic>;
    expect(p['hubo_standby'], isTrue);
    expect(p.containsKey('horas_standby'), isFalse);
  });

  testWidgets('si cambia la lectura, las firmas se borran', (tester) async {
    await abrir(tester);
    await tester.enterText(lectura, '1008');
    await tocar(tester, find.byKey(const Key('firmar-operario')));
    expect(find.text('Firmado (cambiar)'), findsOneWidget);
    await tester.enterText(lectura, '1009');
    await tester.pumpAndSettle();
    expect(find.text('Firmado (cambiar)'), findsNothing);
    expect(find.text('El reporte cambió. Firmen de nuevo.'), findsOneWidget);
    expect(captura.descartadas, ['/f1.png']);
  });

  testWidgets('sin representante sale igual y después firma varios de una vez', (tester) async {
    datos['firmas_pendientes'] = [
      {'client_id': 's1', 'fecha': '2026-10-11', 'equipo': 'EXC-1', 'unidad': 'h', 'trabajado': 8.5, 'lectura_final': 990},
    ];
    await abrir(tester);
    expect(find.text('Un reporte sin firma de la obra.'), findsOneWidget);
    await tester.enterText(lectura, '1008');
    await tocar(tester, find.byKey(const Key('firmar-operario')));
    await tocar(tester, find.byKey(const Key('sin-representante')));
    await tocar(tester, enviar);

    final hoy = (await cola.deTipo('reporte_diario')).single;
    expect((jsonDecode(hoy.payload) as Map).containsKey('representante_nombre'), isFalse);
    expect(find.text('2 reportes sin firma de la obra.'), findsOneWidget);

    await tocar(tester, find.byKey(const Key('abrir-sin-firma')));
    await tocar(tester, find.text('Firmar (2)'));
    await firmaLaObra(tester);
    expect(find.text('2 reportes firmados.'), findsOneWidget);
    expect(find.byKey(const Key('abrir-sin-firma')), findsNothing);
    final p = jsonDecode((await cola.deTipo('firma_obra')).single.payload) as Map<String, dynamic>;
    expect(p['reportes'], unorderedEquals([hoy.clientId, 's1']));
    expect(await adjuntos.todos(), hasLength(3));
  });

  testWidgets('con la red lenta la firma no deja el botón apagado', (tester) async {
    datos['firmas_pendientes'] = [
      {'client_id': 's1', 'fecha': '2026-10-11', 'equipo': 'EXC-1', 'unidad': 'h', 'lectura_final': 990},
    ];
    await abrir(tester, enviarFirma: () => Completer<void>().future); // nunca termina
    await tocar(tester, find.byKey(const Key('abrir-sin-firma')));
    await tocar(tester, find.text('Firmar (1)'));
    await firmaLaObra(tester);
    expect(find.text('Reporte firmado.'), findsOneWidget);
    expect(find.byKey(const Key('abrir-sin-firma')), findsNothing);
  });

  testWidgets('sin firmar el botón va lleno; firmado, con borde', (tester) async {
    await abrir(tester);
    final boton = find.byKey(const Key('firmar-operario'));
    expect(find.descendant(of: boton, matching: find.bySubtype<FilledButton>()), findsOneWidget);
    await tester.enterText(lectura, '1008');
    await tocar(tester, boton);
    expect(find.descendant(of: boton, matching: find.bySubtype<OutlinedButton>()), findsOneWidget);
  });
}
