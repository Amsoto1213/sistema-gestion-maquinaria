import 'package:campo/core/notificaciones/notificaciones.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('la notificación dice el día del reporte en hora de Colombia', () {
    // 4 nov 2026 02:00 UTC = 3 nov 21:00 en Colombia
    expect(
      textoReporteNoEnviado(DateTime.utc(2026, 11, 4, 2)),
      'Su reporte del 03/11 no se pudo enviar. Abra la app.',
    );
  });
}
