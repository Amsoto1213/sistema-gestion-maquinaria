import 'package:campo/features/control_diario/fecha_colombia.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a las 23:00 de Colombia sigue siendo el mismo día (04:00 UTC del siguiente)', () {
    final instante = DateTime.utc(2026, 10, 14, 4, 0); // 23:00 del 13 en Colombia
    expect(fechaColombia(instante), '2026-10-13');
    expect(fechaColombiaLegible(instante), '13/10/2026');
  });

  test('a las 00:30 de Colombia ya es el día nuevo', () {
    final instante = DateTime.utc(2026, 10, 14, 5, 30); // 00:30 del 14
    expect(fechaColombia(instante), '2026-10-14');
  });

  test('da igual si el DateTime viene local o UTC', () {
    final utc = DateTime.utc(2026, 1, 1, 12);
    expect(fechaColombia(utc.toLocal()), fechaColombia(utc));
  });
}
