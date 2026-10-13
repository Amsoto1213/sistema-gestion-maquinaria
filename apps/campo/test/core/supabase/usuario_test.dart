import 'package:campo/core/supabase/usuario.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Usuario.normalizar', () {
    test('quita espacios y pasa a minúsculas', () {
      expect(Usuario.normalizar('  Fredy.Soto '), 'fredy.soto');
    });

    test('acepta letras, números, punto, guion y guion bajo', () {
      expect(Usuario.normalizar('op_1-a.b'), 'op_1-a.b');
    });

    test('rechaza vacío, muy corto y muy largo', () {
      expect(Usuario.normalizar(''), isNull);
      expect(Usuario.normalizar('ab'), isNull);
      expect(Usuario.normalizar('a' * 31), isNull);
      expect(Usuario.normalizar('a' * 30), 'a' * 30);
    });

    test('rechaza espacios internos, @ y tildes', () {
      expect(Usuario.normalizar('juan perez'), isNull);
      expect(Usuario.normalizar('juan@hyn.local'), isNull);
      expect(Usuario.normalizar('josé'), isNull);
    });
  });
}
