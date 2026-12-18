import 'package:campo/core/datos_campo/asignacion_campo.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> datos({
  Object? ultima = 1040.5,
  Object? base = 1000,
  String unidad = 'h',
  Map<String, dynamic>? parametros,
}) =>
    {
      'perfil': {'id': 'op-1', 'rol': 'operador'},
      'asignacion': {
        'obra': {'id': 'obra-1', 'nombre': 'Obra Prueba'},
        'equipo': {
          'id': 'eq-1',
          'codigo': 'EXC-1',
          'marca': 'HITACHI',
          'linea': 'ZX210LC-5B',
          'unidad': unidad,
          'ultima_lectura': ultima,
          'lectura_base': base,
        },
      },
      'parametros': parametros ?? {'max_horas_dia': 24},
    };

void main() {
  test('arma obra, equipo y lectura anterior desde datos_campo', () {
    final a = AsignacionCampo.desde(datos())!;
    expect(a.operadorId, 'op-1');
    expect(a.obraNombre, 'Obra Prueba');
    expect(a.equipoCodigo, 'EXC-1');
    expect(a.equipoDescripcion, 'HITACHI ZX210LC-5B');
    expect(a.lecturaAnterior, 1040.5);
    expect(a.esHoras, isTrue);
    expect(a.maxHoras, 24);
  });

  test('vehículo sin obra fija: dice "Sin obra fija" y no manda obra', () {
    final d = datos();
    (d['asignacion'] as Map).remove('obra');
    final a = AsignacionCampo.desde(d)!;
    expect(a.obraId, isNull);
    expect(a.obraNombre, 'Sin obra fija');
  });

  test('sin última lectura usa la lectura base', () {
    expect(AsignacionCampo.desde(datos(ultima: null))!.lecturaAnterior, 1000);
  });

  test('sin ninguna lectura (primer reporte): null', () {
    expect(AsignacionCampo.desde(datos(ultima: null, base: null))!.lecturaAnterior, isNull);
  });

  test('sin asignación o sin datos: null', () {
    expect(AsignacionCampo.desde(null), isNull);
    expect(AsignacionCampo.desde({'perfil': {'id': 'x'}, 'asignacion': null}), isNull);
  });

  test('sin parámetro max_horas_dia usa 24', () {
    expect(AsignacionCampo.desde(datos(parametros: {}))!.maxHoras, 24);
  });

  test('lee la lista de actividades y descarta filas malas', () {
    final d = datos()
      ..['actividades'] = [
        {'id': 1, 'nombre': 'Excavación'},
        {'id': 2, 'nombre': 'Compactación'},
        {'id': 'x', 'nombre': 'mala'},
      ];
    final a = AsignacionCampo.desde(d)!;
    expect(a.actividades.map((x) => x.nombre), ['Excavación', 'Compactación']);
    expect(AsignacionCampo.desde(datos())!.actividades, isEmpty);
  });
}
