import 'package:campo/features/solicitud_combustible/boton_pedir_combustible.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<String?> abrir(WidgetTester tester, {DateTime? ultimo}) async {
    String? resultado = 'sin cerrar';
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              resultado = await showModalBottomSheet<String>(
                context: context,
                builder: (_) => HojaPedirCombustible(equipo: 'VOL-01', ultimoPedido: ultimo),
              );
            },
            child: const Text('abrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    return resultado;
  }

  testWidgets('Pedir devuelve la nota escrita', (tester) async {
    String? resultado;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              resultado = await showModalBottomSheet<String>(
                context: context,
                builder: (_) => const HojaPedirCombustible(equipo: 'VOL-01'),
              );
            },
            child: const Text('abrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Pedir combustible para VOL-01'), findsOneWidget);
    expect(find.byKey(const Key('aviso-ya-pidio')), findsNothing);
    await tester.enterText(find.byType(TextField), 'En la cantera');
    await tester.tap(find.byKey(const Key('confirmar-pedido')));
    await tester.pumpAndSettle();
    expect(resultado, 'En la cantera');
  });

  testWidgets('avisa si ya pidió hace poco', (tester) async {
    await abrir(tester, ultimo: DateTime(2026, 12, 16, 9, 5));
    expect(find.byKey(const Key('aviso-ya-pidio')), findsOneWidget);
    expect(find.textContaining('09:05'), findsOneWidget);
  });
}
