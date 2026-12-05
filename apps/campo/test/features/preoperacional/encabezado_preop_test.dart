import 'package:campo/features/preoperacional/encabezado_preop.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('encabezado con los datos que existen, sin inventar los vacíos', () {
    final datos = encabezadoPreop({
      'perfil': {
        'nombre': 'Fredy',
        'cedula': '123',
        'licencia_numero': 'L-9',
        'licencia_vence': '2027-03-01',
      },
      'asignacion': {
        'obra': {'nombre': 'Obra Prueba'},
        'equipo': {
          'codigo': 'EXC-1',
          'marca': 'HITACHI',
          'linea': 'ZX210',
          'placa': null,
          'serie': ' ',
          'modelo_anio': 2019,
          'unidad': 'h',
          'proximo_mant_lectura': 1250.5,
          'ultimo_mant_fecha': '2026-09-30',
        },
      },
    });
    final mapa = {for (final d in datos) d.etiqueta: d.valor};
    expect(mapa['Obra'], 'Obra Prueba');
    expect(mapa['Equipo'], 'EXC-1 · HITACHI ZX210');
    expect(mapa.containsKey('Placa'), isFalse);
    expect(mapa.containsKey('Serie'), isFalse);
    expect(mapa['Modelo'], '2019');
    expect(mapa['Próximo mant.'], '1250,5 h');
    expect(mapa['Último mant.'], '30/09/2026');
    expect(mapa['Operador'], 'Fredy · C.C. 123');
    expect(mapa['Licencia'], 'L-9 · vence 01/03/2027');
  });

  test('exigePreoperacional lee el parámetro', () {
    expect(exigePreoperacional({'parametros': {'exigir_preoperacional': true}}), isTrue);
    expect(exigePreoperacional({'parametros': {'exigir_preoperacional': false}}), isFalse);
    expect(exigePreoperacional(null), isFalse);
  });
}
