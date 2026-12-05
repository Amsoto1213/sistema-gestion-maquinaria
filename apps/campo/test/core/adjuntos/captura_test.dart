import 'dart:math';
import 'dart:typed_data';

import 'package:campo/core/adjuntos/captura.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test('una foto pequeña sale igual', () {
    final bytes = Uint8List.fromList(List.filled(1000, 7));
    expect(identical(ajustarFoto(bytes), bytes), isTrue);
  });

  test('una foto pesada queda bajo 500 KB', () {
    // Ruido: lo peor para JPEG. A calidad 100 pesa varios MB.
    final r = Random(1);
    final foto = img.Image(width: 2000, height: 1500);
    for (final p in foto) {
      p
        ..r = r.nextInt(256)
        ..g = r.nextInt(256)
        ..b = r.nextInt(256);
    }
    final original = img.encodeJpg(foto, quality: 100);
    expect(original.length, greaterThan(limiteFotoBytes));

    final ajustada = ajustarFoto(original);
    expect(ajustada.length, lessThanOrEqualTo(limiteFotoBytes));
    final leida = img.decodeJpg(ajustada)!;
    expect(max(leida.width, leida.height), lessThanOrEqualTo(1280));
  });
}
