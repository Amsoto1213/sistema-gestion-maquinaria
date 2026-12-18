import 'package:campo/features/tanqueos/con_pestana_tanqueo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> abrir(WidgetTester tester, Future<bool> Function() puede) async {
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: ConPestanaTanqueo(
          inicio: const Scaffold(body: Text('pantalla de su máquina')),
          tituloInicio: 'Control diario',
          iconoInicio: Icons.assignment_outlined,
          tanquear: const Scaffold(body: Text('pantalla de tanqueo')),
          puedeTanquear: puede,
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('sin permiso: solo su pantalla, sin pestañas', (tester) async {
    await abrir(tester, () async => false);
    expect(find.text('pantalla de su máquina'), findsOneWidget);
    expect(find.byKey(const Key('pestanas')), findsNothing);
    expect(find.text('Tanquear'), findsNothing);
  });

  testWidgets('con permiso: pestaña Tanquear que abre la pantalla de tanqueo', (tester) async {
    await abrir(tester, () async => true);
    expect(find.byKey(const Key('pestanas')), findsOneWidget);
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
    expect(find.byKey(const Key('pestanas')), findsNothing);
    expect(find.text('pantalla de su máquina'), findsOneWidget);
    expect(find.text('pantalla de tanqueo'), findsNothing);
  });
}
