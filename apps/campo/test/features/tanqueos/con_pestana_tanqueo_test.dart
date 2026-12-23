import 'dart:async';

import 'package:campo/features/novedades/novedades_repository.dart';
import 'package:campo/features/tanqueos/con_pestana_tanqueo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> abrir(
    WidgetTester tester,
    Future<bool> Function() puede, {
    Stream<void>? cambios,
    Future<void> Function({required bool completo})? traer,
    Future<BloqueoEquipo?> Function()? bloqueo,
    bool conNovedades = true,
  }) async {
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: ConPestanaTanqueo(
          inicio: const Scaffold(body: Text('pantalla de su máquina')),
          tituloInicio: 'Control diario',
          iconoInicio: Icons.assignment_outlined,
          tanquear: const Scaffold(body: Text('pantalla de tanqueo')),
          conNovedades: conNovedades,
          novedades: const Scaffold(body: Text('sus novedades')),
          leerBloqueo: bloqueo ?? () async => null,
          misReportes: const Scaffold(body: Text('lista de lo que hizo')),
          puedeTanquear: puede,
          cambios: cambios ?? const Stream.empty(),
          traer: traer ?? ({required completo}) async {},
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('sin permiso: su pantalla y Mis reportes, sin Tanquear', (tester) async {
    await abrir(tester, () async => false);
    expect(find.text('pantalla de su máquina'), findsOneWidget);
    expect(find.byKey(const Key('pestana-tanquear')), findsNothing);
    expect(find.text('Tanquear'), findsNothing);
    await tester.tap(find.text('Mis reportes'));
    await tester.pumpAndSettle();
    expect(find.text('lista de lo que hizo'), findsOneWidget);
    await tester.tap(find.text('Control diario'));
    await tester.pumpAndSettle();
    expect(find.text('lista de lo que hizo'), findsNothing);
    expect(find.text('pantalla de su máquina'), findsOneWidget);
  });

  testWidgets('Novedades sale a quien tiene máquina, no al encargado', (tester) async {
    await abrir(tester, () async => false);
    await tester.tap(find.byKey(const Key('pestana-novedades')));
    await tester.pumpAndSettle();
    expect(find.text('sus novedades'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await abrir(tester, () async => false, conNovedades: false);
    expect(find.byKey(const Key('pestana-novedades')), findsNothing);
  });

  testWidgets('si bloquean la máquina con la app abierta, el aviso sale solo y se va al liberarla', (tester) async {
    BloqueoEquipo? bloqueo;
    final cambios = StreamController<void>.broadcast();
    addTearDown(cambios.close);
    await abrir(tester, () async => false, cambios: cambios.stream, bloqueo: () async => bloqueo,
        traer: ({required completo}) async => cambios.add(null));
    expect(find.byKey(const Key('aviso-bloqueo')), findsNothing);
    bloqueo = const BloqueoEquipo(equipo: 'EXC-02', motivo: 'Manguera rota');
    await tester.pump(ConPestanaTanqueo.cadaCuanto);
    await tester.pumpAndSettle();
    expect(find.text('Equipo EXC-02 bloqueado. No lo opere.'), findsOneWidget);
    expect(find.text('Manguera rota'), findsOneWidget);
    bloqueo = null;
    await tester.pump(ConPestanaTanqueo.cadaCuanto);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('aviso-bloqueo')), findsNothing);
  });

  testWidgets('con permiso: pestaña Tanquear que abre la pantalla de tanqueo', (tester) async {
    await abrir(tester, () async => true);
    expect(find.byKey(const Key('pestana-tanquear')), findsOneWidget);
    expect(find.text('Control diario'), findsOneWidget);
    // La de tanqueo no se construye hasta que la abre.
    expect(find.text('pantalla de tanqueo'), findsNothing);

    await tester.tap(find.text('Tanquear'));
    await tester.pumpAndSettle();
    expect(find.text('pantalla de tanqueo'), findsOneWidget);

    await tester.tap(find.text('Control diario'));
    await tester.pumpAndSettle();
    expect(find.text('pantalla de su máquina'), findsOneWidget);
  });

  testWidgets('si le quitan el permiso estando en Tanquear, vuelve a su pantalla', (tester) async {
    var puede = true;
    await abrir(tester, () async => puede);
    await tester.tap(find.text('Tanquear'));
    await tester.pumpAndSettle();
    expect(find.text('pantalla de tanqueo'), findsOneWidget);

    puede = false;
    // Al volver a la app se revisa el permiso.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pestana-tanquear')), findsNothing);
    expect(find.text('pantalla de su máquina'), findsOneWidget);
    expect(find.text('pantalla de tanqueo'), findsNothing);
  });

  testWidgets('permiso dado con la app abierta: la pestaña sale sola en un minuto', (tester) async {
    var puede = false;
    final cambios = StreamController<void>.broadcast();
    addTearDown(cambios.close);
    final pedidos = <bool>[];
    await abrir(tester, () async => puede, cambios: cambios.stream, traer: ({required completo}) async {
      pedidos.add(completo);
      // Lo que hace el servidor: los datos nuevos llegan a la caché y esta avisa.
      if (puede) cambios.add(null);
    });
    expect(find.byKey(const Key('pestana-tanquear')), findsNothing);

    puede = true; // la administradora le da el permiso
    await tester.pump(ConPestanaTanqueo.cadaCuanto);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pestana-tanquear')), findsOneWidget);
    expect(pedidos, [false, false]);
  });

  testWidgets('al volver a la app trae los datos; sin señal sigue como estaba', (tester) async {
    final pedidos = <bool>[];
    await abrir(tester, () async => true, traer: ({required completo}) async {
      pedidos.add(completo);
      throw Exception('sin señal');
    });
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(pedidos, [false, true]);
    expect(find.byKey(const Key('pestana-tanquear')), findsOneWidget);
  });
}
