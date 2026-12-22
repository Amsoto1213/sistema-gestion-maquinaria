import 'package:flutter/material.dart';

import 'tema.dart';

/// Símbolo de H&N con el nombre de la app. Solo el símbolo: el logo completo
/// que hay dice "CONTRUCTORES", sin la S.
class MarcaHyn extends StatelessWidget {
  const MarcaHyn({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset('assets/simbolo-hyn.png', height: 96, excludeFromSemantics: true),
        const SizedBox(height: 16),
        const Text.rich(
          TextSpan(
            text: 'H',
            children: [
              TextSpan(text: '&', style: TextStyle(color: ColoresHyn.naranja)),
              TextSpan(text: 'N Maquinaria'),
            ],
          ),
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: ColoresHyn.marino),
        ),
      ],
    );
  }
}
