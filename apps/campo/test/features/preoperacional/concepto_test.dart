import 'package:campo/features/preoperacional/concepto.dart';
import 'package:campo/features/preoperacional/plantilla_preop.dart';
import 'package:flutter_test/flutter_test.dart';

const frenos = ItemPlantilla(
    id: 'i1', numero: 1, seccion: 'FRENOS', seccionOrden: 2, texto: 'Frenos', critico: true);
const luces = ItemPlantilla(
    id: 'i2', numero: 2, seccion: 'LUCES', seccionOrden: 1, texto: 'Luces', critico: false);
const pito = ItemPlantilla(
    id: 'i3', numero: 3, seccion: 'LUCES', seccionOrden: 1, texto: 'Pito', critico: false);
const items = [frenos, luces, pito];

void main() {
  group('calcularConcepto (regla 7, igual que el servidor)', () {
    test('todo B o N/A: APTO', () {
      expect(
        calcularConcepto(items, {
          'i1': Calificacion.bueno,
          'i2': Calificacion.noAplica,
          'i3': Calificacion.bueno,
        }),
        Concepto.apto,
      );
    });

    test('un M no crítico: RESTR.', () {
      expect(
        calcularConcepto(items, {
          'i1': Calificacion.bueno,
          'i2': Calificacion.malo,
          'i3': Calificacion.bueno,
        }),
        Concepto.restringido,
      );
    });

    test('un crítico en M: NO APTO, aunque haya otros M', () {
      expect(
        calcularConcepto(items, {
          'i1': Calificacion.malo,
          'i2': Calificacion.malo,
          'i3': Calificacion.bueno,
        }),
        Concepto.noApto,
      );
    });

    test('un ítem sin calificar: INCOMPLETO (borrador, no se envía)', () {
      expect(
        calcularConcepto(items, {'i1': Calificacion.malo, 'i2': Calificacion.bueno}),
        Concepto.incompleto,
      );
    });
  });

  group('faltaParaEnviar', () {
    final todoBueno = {for (final i in items) i.id: Calificacion.bueno};

    test('pide la lectura de inicio con forma de lectura', () {
      expect(
        faltaParaEnviar(
            items: items, calificaciones: todoBueno, observaciones: {}, lecturaTexto: '', pideLectura: true),
        'Escriba la lectura de inicio.',
      );
      expect(
        faltaParaEnviar(
            items: items, calificaciones: todoBueno, observaciones: {}, lecturaTexto: '12,55', pideLectura: true),
        contains('un decimal'),
      );
      expect(
        faltaParaEnviar(
            items: items, calificaciones: todoBueno, observaciones: {}, lecturaTexto: '', pideLectura: false),
        isNull,
      );
    });

    test('cuenta los ítems sin calificar', () {
      expect(
        faltaParaEnviar(
            items: items,
            calificaciones: {'i1': Calificacion.bueno},
            observaciones: {},
            lecturaTexto: '100',
            pideLectura: true),
        'Faltan calificar 2 ítems.',
      );
    });

    test('cada M necesita observación', () {
      final cal = {...todoBueno, 'i1': Calificacion.malo, 'i3': Calificacion.malo};
      expect(
        faltaParaEnviar(
            items: items, calificaciones: cal, observaciones: {'i3': 'No suena'}, lecturaTexto: '100', pideLectura: true),
        'Escriba qué pasa en el ítem 1.',
      );
      expect(
        faltaParaEnviar(
            items: items,
            calificaciones: cal,
            observaciones: {'i1': 'Largos', 'i3': 'No suena'},
            lecturaTexto: '100',
            pideLectura: true),
        isNull,
      );
    });

    test('cada M necesita foto (o la nota de que la cámara no abrió) y al final la firma', () {
      final cal = {...todoBueno, 'i1': Calificacion.malo, 'i3': Calificacion.malo};
      final obs = {'i1': 'Largos', 'i3': 'No suena'};
      String? falta({Set<String>? conFoto, bool? firmado}) => faltaParaEnviar(
          items: items,
          calificaciones: cal,
          observaciones: obs,
          lecturaTexto: '100',
          pideLectura: true,
          itemsConFoto: conFoto,
          firmado: firmado);
      expect(falta(conFoto: {}, firmado: true), 'Tome la foto de los ítems 1, 3.');
      expect(falta(conFoto: {'i1'}, firmado: true), 'Tome la foto del ítem 3.');
      // Un ítem en B con foto no cuenta: lo que importa son los M.
      expect(falta(conFoto: {'i1', 'i3'}, firmado: false), 'Falta su firma.');
      expect(falta(conFoto: {'i1', 'i3'}, firmado: true), isNull);
    });
  });

  group('PlantillaPreop.desde', () {
    test('arma secciones en el orden del formato y descarta ítems mal formados', () {
      final p = PlantillaPreop.desde({
        'plantilla': {
          'id': 'pl-1',
          'titulo': 'EXCAVADORAS',
          'codigo_formato': 'FT-SST-001-EX',
          'version': 2,
          'items': [
            {'id': 'i1', 'numero': 1, 'seccion': 'FRENOS', 'seccion_orden': 2, 'texto': 'Frenos', 'critico': true},
            {'id': 'i3', 'numero': 3, 'seccion': 'LUCES', 'seccion_orden': 1, 'texto': 'Pito'},
            {'id': 'i2', 'numero': 2, 'seccion': 'LUCES', 'seccion_orden': 1, 'texto': 'Luces'},
            {'numero': 9, 'texto': 'sin id'},
          ],
        },
      })!;
      expect(p.items.map((i) => i.numero), [1, 2, 3]);
      expect(p.secciones.map((s) => s.nombre), ['LUCES', 'FRENOS']);
      expect(p.secciones.first.items.map((i) => i.numero), [2, 3]);
      expect(p.items.first.critico, isTrue);
    });

    test('sin plantilla (equipo menor u otro rol): null', () {
      expect(PlantillaPreop.desde({'plantilla': null}), isNull);
      expect(PlantillaPreop.desde(null), isNull);
    });
  });
}
