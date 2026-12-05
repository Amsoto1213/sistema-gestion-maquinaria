import 'package:campo/core/cola/enviador_cola.dart';
import 'package:campo/core/cola/escucha_red.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('si la conexión aún no sirve, vuelve a intentar tras las esperas', () async {
    final esperas = <Duration>[];
    var pasadas = 0;
    await vaciarAlVolverLaRed(
      () async {
        pasadas++;
        // Las dos primeras, sin conexión real todavía.
        return pasadas < 3 ? const ResultadoVaciado(porReintentar: 1) : const ResultadoVaciado(enviados: 1);
      },
      dormir: (d) async => esperas.add(d),
    );
    expect(pasadas, 3);
    expect(esperas, const [Duration(seconds: 10), Duration(seconds: 30)]);
  });

  test('si la primera pasada termina, no espera nada', () async {
    var pasadas = 0;
    await vaciarAlVolverLaRed(
      () async {
        pasadas++;
        return const ResultadoVaciado(enviados: 1);
      },
      dormir: (_) async => fail('no debía esperar'),
    );
    expect(pasadas, 1);
  });

  test('un error en una pasada no corta los reintentos', () async {
    var pasadas = 0;
    await vaciarAlVolverLaRed(
      () async {
        pasadas++;
        if (pasadas == 1) throw Exception('base ocupada');
        return const ResultadoVaciado();
      },
      dormir: (_) async {},
    );
    expect(pasadas, 2);
  });
}
