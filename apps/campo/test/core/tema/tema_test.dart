import 'package:campo/core/tema/tema.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double contraste(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return ((la > lb ? la : lb) + 0.05) / ((la > lb ? lb : la) + 0.05);
}

void main() {
  test('los colores de la marca se leen bajo el sol (contraste de 7 o más)', () {
    final t = temaHyn();
    expect(contraste(t.colorScheme.primary, t.colorScheme.onPrimary), greaterThan(7));
    expect(contraste(t.colorScheme.secondaryContainer, t.colorScheme.onSecondaryContainer), greaterThan(7));
    expect(contraste(t.appBarTheme.backgroundColor!, t.appBarTheme.foregroundColor!), greaterThan(7));
    expect(contraste(t.colorScheme.surface, t.colorScheme.onSurface), greaterThan(7));
  });
}
