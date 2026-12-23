import 'package:campo/features/inicio/destino.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('decidirDestino', () {
    test('sin sesión va a login, tenga o no rol en caché', () {
      expect(decidirDestino(haySesion: false, rol: null), Destino.login);
      expect(decidirDestino(haySesion: false, rol: 'operador'), Destino.login);
    });

    test('operador va al control diario', () {
      expect(decidirDestino(haySesion: true, rol: 'operador'), Destino.controlDiario);
    });

    test('admin ve el aviso de panel web', () {
      expect(decidirDestino(haySesion: true, rol: 'admin'), Destino.panelAdmin);
    });

    test('el conductor de volqueta va a su inicio de viajes', () {
      expect(decidirDestino(haySesion: true, rol: 'volquetero'), Destino.conductor);
    });

    test('encargado, mecánico y un rol que esta versión no conoce', () {
      expect(decidirDestino(haySesion: true, rol: 'combustible'), Destino.combustible);
      expect(decidirDestino(haySesion: true, rol: 'mecanico'), Destino.mecanico);
      expect(decidirDestino(haySesion: true, rol: 'nuevo'), Destino.actualizar);
    });

    test('con sesión pero sin datos en caché ni red: sinDatosSinSenal', () {
      expect(decidirDestino(haySesion: true, rol: null), Destino.sinDatosSinSenal);
    });
  });
}
