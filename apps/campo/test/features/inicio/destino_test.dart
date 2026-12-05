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

    test('el conductor de volqueta va al preoperacional', () {
      expect(decidirDestino(haySesion: true, rol: 'volquetero'), Destino.preoperacional);
    });

    test('los demás roles ven próximamente', () {
      for (final rol in ['combustible', 'mecanico']) {
        expect(decidirDestino(haySesion: true, rol: rol), Destino.proximamente);
      }
    });

    test('con sesión pero sin datos en caché ni red: sinDatosSinSenal', () {
      expect(decidirDestino(haySesion: true, rol: null), Destino.sinDatosSinSenal);
    });
  });
}
