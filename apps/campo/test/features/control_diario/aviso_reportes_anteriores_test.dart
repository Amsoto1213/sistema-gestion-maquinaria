import 'package:campo/features/control_diario/aviso_reportes_anteriores.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pintar(WidgetTester tester, int cantidad, VoidCallback alPulsar) {
    return tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AvisoReportesAnteriores(cantidad: cantidad, onReintentar: alPulsar),
      ),
    ));
  }

  testWidgets('uno: frase en singular y botón Reintentar', (tester) async {
    var pulsado = false;
    await pintar(tester, 1, () => pulsado = true);

    expect(find.text('Un reporte de otro día no se pudo enviar.'), findsOneWidget);
    await tester.tap(find.text('Reintentar'));
    expect(pulsado, isTrue);
  });

  testWidgets('varios: dice cuántos', (tester) async {
    await pintar(tester, 2, () {});

    expect(find.text('2 reportes de otros días no se pudieron enviar.'), findsOneWidget);
  });
}
