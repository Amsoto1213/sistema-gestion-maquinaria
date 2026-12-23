import 'package:flutter/material.dart';

/// Arriba de la pantalla: hay controles diarios sin la firma del representante
/// de la obra (HU-37). Se pueden firmar todos de una vez, también sin señal.
class AvisoFirmasPendientes extends StatelessWidget {
  const AvisoFirmasPendientes({super.key, required this.cantidad, required this.onFirmar});

  final int cantidad;
  final VoidCallback onFirmar;

  @override
  Widget build(BuildContext context) {
    final texto = cantidad == 1 ? 'Un reporte sin firma de la obra.' : '$cantidad reportes sin firma de la obra.';
    return Card(
      color: Colors.amber.shade50,
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(Icons.draw, color: Colors.amber.shade900),
            const SizedBox(width: 8),
            Expanded(child: Text(texto, style: const TextStyle(fontSize: 16))),
            const SizedBox(width: 8),
            FilledButton(key: const Key('abrir-sin-firma'), onPressed: onFirmar, child: const Text('Firmar')),
          ],
        ),
      ),
    );
  }
}
