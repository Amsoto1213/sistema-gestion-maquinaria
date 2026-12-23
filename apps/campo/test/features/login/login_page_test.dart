import 'package:campo/features/login/login_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('la clave empieza oculta y el ojo la deja ver y ocultar', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: LoginPage())));
    bool oculta() => tester.widget<TextField>(find.byKey(const Key('clave'))).obscureText;
    await tester.enterText(find.byKey(const Key('clave')), 'Secreta1');
    expect(oculta(), isTrue);
    await tester.tap(find.byKey(const Key('ver-clave')));
    await tester.pump();
    expect(oculta(), isFalse);
    expect(find.text('Secreta1'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ver-clave')));
    await tester.pump();
    expect(oculta(), isTrue);
  });
}
