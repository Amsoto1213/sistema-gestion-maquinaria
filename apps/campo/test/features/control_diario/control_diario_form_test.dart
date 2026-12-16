import 'package:campo/features/control_diario/control_diario_form.dart';
import 'package:flutter_test/flutter_test.dart';

ResultadoControl validar(
  String texto, {
  double? anterior = 1000,
  String unidad = 'h',
  Set<NovedadDiaria> novedades = const {},
  String otro = '',
}) {
  return validarControlDiario(
    lecturaTexto: texto,
    lecturaAnterior: anterior,
    unidad: unidad,
    maxHoras: 24,
    novedades: novedades,
    otroTexto: otro,
  );
}

void main() {
  group('leerLectura', () {
    test('acepta entero, punto o coma con un decimal', () {
      expect(leerLectura('1250'), 1250);
      expect(leerLectura('1250.5'), 1250.5);
      expect(leerLectura(' 1250,5 '), 1250.5);
    });

    test('rechaza más de un decimal, negativos y texto', () {
      expect(leerLectura('1250,55'), isNull);
      expect(leerLectura('-5'), isNull);
      expect(leerLectura('12a'), isNull);
      expect(leerLectura(''), isNull);
    });
  });

  group('validarControlDiario', () {
    test('final mayor que la anterior calcula lo trabajado', () {
      final r = validar('1008,5');
      expect(r.esValido, isTrue);
      expect(r.lecturaFinal, 1008.5);
      expect(r.trabajado, 8.5);
    });

    test('final igual a la anterior es válido (0 horas)', () {
      final r = validar('1000');
      expect(r.esValido, isTrue);
      expect(r.trabajado, 0);
    });

    test('final menor que la anterior se avisa', () {
      final r = validar('999');
      expect(r.esValido, isFalse);
      expect(r.error, contains('menor'));
    });

    test('más de 24 h en equipo en horas se avisa; exactamente 24 pasa', () {
      expect(validar('1025').esValido, isFalse);
      expect(validar('1024').esValido, isTrue);
    });

    test('en km no hay tope de 24', () {
      final r = validar('1500', unidad: 'km');
      expect(r.esValido, isTrue);
      expect(r.trabajado, 500);
    });

    test('primer reporte sin lectura anterior: válido y sin trabajado', () {
      final r = validar('5000', anterior: null);
      expect(r.esValido, isTrue);
      expect(r.trabajado, isNull);
    });

    test('"Otro" sin texto se avisa; con texto pasa', () {
      expect(validar('1005', novedades: {NovedadDiaria.otro}).esValido, isFalse);
      expect(
        validar('1005', novedades: {NovedadDiaria.otro}, otro: 'Se soltó una manguera')
            .esValido,
        isTrue,
      );
    });

    test('vacío y con formato raro se avisan', () {
      expect(validar('').error, contains('Escriba'));
      expect(validar('mil').error, contains('números'));
    });
  });

  test('formatoLectura usa coma y quita el .0', () {
    expect(formatoLectura(1250), '1250');
    expect(formatoLectura(1250.5), '1250,5');
  });

  group('equipo NO APTO por el preoperacional de hoy', () {
    ResultadoControl validar(Set<NovedadDiaria> novedades) => validarControlDiario(
          lecturaTexto: '1000',
          lecturaAnterior: 1000,
          unidad: 'h',
          maxHoras: 24,
          novedades: novedades,
          otroTexto: 'x',
          equipoNoApto: true,
        );

    test('exige varado o mantenimiento', () {
      expect(validar({}).esValido, isFalse);
      expect(validar({NovedadDiaria.pinchado}).esValido, isFalse);
      expect(validar({NovedadDiaria.varado, NovedadDiaria.otro}).esValido, isFalse);
    });

    test('admite varado, mantenimiento o los dos', () {
      expect(validar({NovedadDiaria.varado}).esValido, isTrue);
      expect(validar({NovedadDiaria.mantenimiento}).esValido, isTrue);
      expect(validar({NovedadDiaria.varado, NovedadDiaria.mantenimiento}).esValido, isTrue);
    });
  });

  group('actividad del día (MTO-PRC-003)', () {
    ResultadoControl conActividad({
      int? id,
      bool otra = false,
      String texto = '',
      Set<NovedadDiaria> novedades = const {},
    }) =>
        validarControlDiario(
          lecturaTexto: '1008',
          lecturaAnterior: 1000,
          unidad: 'h',
          maxHoras: 24,
          novedades: novedades,
          otroTexto: '',
          hayActividades: true,
          actividadId: id,
          actividadOtra: otra,
          actividadOtraTexto: texto,
        );

    test('con lista de actividades pide escoger una', () {
      expect(conActividad().error, 'Escoja la actividad del día.');
      expect(conActividad(id: 3).esValido, isTrue);
    });

    test('"Otra" exige escribirla', () {
      expect(conActividad(otra: true).error, 'Escriba cuál fue la actividad en "Otra".');
      expect(conActividad(otra: true, texto: 'Riego de vía').esValido, isTrue);
    });

    test('un día de lluvia o sin acceso no pide actividad', () {
      expect(conActividad(novedades: {NovedadDiaria.lluvia}).esValido, isTrue);
      expect(conActividad(novedades: {NovedadDiaria.sinAcceso}).esValido, isTrue);
    });

    test('sin lista (caché viejo) no la pide', () {
      expect(validar('1008').esValido, isTrue);
    });
  });
}
