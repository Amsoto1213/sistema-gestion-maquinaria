import 'package:campo/features/items/campos_extra.dart';
import 'package:campo/features/items/campos_formulario.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> item(String id, String tipo,
        {String formulario = 'tanqueo', List<String> tipos = const [], List<String>? equipos, bool obligatorio = false}) =>
    {
      'id': id, 'formulario': formulario, 'etiqueta': 'Ítem $id', 'tipo': tipo,
      'opciones': tipo == 'lista' ? ['Mahates', 'Turbaco'] : <String>[],
      'obligatorio': obligatorio, 'tipos_equipo': tipos, 'equipos': ?equipos,
    };

void main() {
  test('solo los del formulario y del tipo de máquina, en su orden', () {
    final datos = {
      'campos_formulario': [
        item('b', 'texto'),
        item('a', 'numero', tipos: ['VOLQUETA']),
        item('c', 'si_no', formulario: 'viaje'),
        item('d', 'foto'), // un tipo que esta versión no conoce no se pide
        'basura',
      ],
    };
    List<String> ids(String f, String? t) => [for (final c in CampoFormulario.de(datos, f, t, equipoId: 'e1')) c.id];
    expect(ids('tanqueo', 'VOLQUETA'), ['b', 'a']);
    expect(ids('tanqueo', 'EXCAVADORA'), ['b']);
    expect(ids('viaje', null), ['c']);
    expect(CampoFormulario.de(const {}, 'viaje', null, equipoId: null), isEmpty, reason: 'servidor sin la migración');
    expect(CampoFormulario.de(null, 'viaje', null, equipoId: null), isEmpty);
  });

  test('un ítem puede ser de una máquina concreta', () {
    final datos = {
      'campos_formulario': [
        item('todas', 'texto'), // sin la clave equipos: caché de antes
        item('exc02', 'texto', equipos: ['exc-02']),
        item('mixto', 'texto', equipos: ['exc-02'], tipos: ['VOLQUETA']),
      ],
    };
    List<String> ids(String? tipo, String? id) =>
        [for (final c in CampoFormulario.de(datos, 'tanqueo', tipo, equipoId: id)) c.id];
    expect(ids('EXCAVADORA', 'exc-02'), ['todas', 'exc02', 'mixto']);
    expect(ids('EXCAVADORA', 'exc-01'), ['todas']);
    expect(ids('VOLQUETA', 'vol-01'), ['todas', 'mixto']);
    expect(ids(null, null), ['todas'], reason: 'bodega no es una máquina');
  });

  group('RespuestasExtra', () {
    const metros = CampoFormulario(id: 'm', etiqueta: 'Metros', tipo: TipoCampo.numero);
    const bomba = CampoFormulario(id: 'b', etiqueta: 'Bomba', tipo: TipoCampo.texto, obligatorio: true);

    test('convierte los números y deja por fuera lo vacío', () {
      final r = RespuestasExtra()
        ..poner('m', ' 12,5 ')
        ..poner('b', '  ')
        ..poner('s', false);
      expect(r.leer(const [metros, bomba]), {'m': 12.5, 's': false});
      r.poner('m', 'doce');
      expect(r.revisar(const [metros]), 'Revise Metros: solo números.');
      r.poner('m', 'NaN');
      expect(r.revisar(const [metros]), isNotNull);
    });

    test('un obligatorio vacío no deja enviar y dice cuál falta', () {
      final r = RespuestasExtra();
      expect(r.aviso(bomba), isNull, reason: 'no regaña antes de intentar enviar');
      expect(r.revisar(const [metros, bomba]), 'Falta responder: Bomba.');
      expect(r.aviso(bomba), 'Falta responder');
      expect(r.aviso(metros), isNull);
      expect(r.revisar(const [bomba]), isNotNull, reason: 'otro toque no lo deja pasar');
      r.poner('b', 'Mahates');
      expect(r.revisar(const [metros, bomba]), isNull);
      expect(r.aviso(bomba), isNull);
    });

    test('un "No" es una respuesta', () {
      const c = CampoFormulario(id: 's', etiqueta: 'Peaje', tipo: TipoCampo.siNo, obligatorio: true);
      expect((RespuestasExtra()..poner('s', false)).revisar(const [c]), isNull);
    });

    test('retoma un borrador y conserva el ítem que ya quitaron', () {
      final r = RespuestasExtra({'m': 12.0, 'viejo': 'dato'});
      expect(r.texto('m'), '12');
      expect(r.leer(const [metros]), {'m': 12.0, 'viejo': 'dato'});
    });
  });

  testWidgets('responde lista y sí o no, y se puede quitar la respuesta', (tester) async {
    final campos = CampoFormulario.de({
      'campos_formulario': [item('l', 'lista', obligatorio: true), item('s', 'si_no'), item('n', 'numero')],
    }, 'tanqueo', null, equipoId: null);
    final r = RespuestasExtra();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (_, setState) => CamposExtra(campos: campos, respuestas: r, onCambio: () => setState(() {})),
        ),
      ),
    ));
    expect(find.text('Ítem l'), findsOneWidget);
    expect(find.text('Ítem s (opcional)'), findsOneWidget);
    await tester.tap(find.text('Turbaco'));
    await tester.tap(find.text('No'));
    await tester.enterText(find.byKey(const Key('item-n')), '3');
    await tester.pumpAndSettle();
    expect(r.leer(campos), {'l': 'Turbaco', 's': false, 'n': 3.0});
    await tester.tap(find.text('Turbaco'));
    await tester.pumpAndSettle();
    expect(r.leer(campos), {'s': false, 'n': 3.0});
  });
}
