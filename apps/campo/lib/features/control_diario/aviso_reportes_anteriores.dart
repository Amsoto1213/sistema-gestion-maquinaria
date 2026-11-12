import 'package:flutter/material.dart';

/// Arriba de la pantalla, sobre el formulario o el reporte de hoy: hay
/// reportes de días anteriores que el servidor no recibió y ya no se
/// reintentan solos. Sin esto quedarían invisibles en el celular.
class AvisoReportesAnteriores extends StatelessWidget {
  const AvisoReportesAnteriores({
    super.key,
    required this.cantidad,
    required this.onReintentar,
  });

  final int cantidad;
  final VoidCallback onReintentar;

  @override
  Widget build(BuildContext context) {
    final texto = cantidad == 1
        ? 'Un reporte de otro día no se pudo enviar.'
        : '$cantidad reportes de otros días no se pudieron enviar.';
    return Card(
      color: Colors.red.shade50,
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(Icons.error_outline, color: Colors.red.shade700),
            const SizedBox(width: 8),
            Expanded(child: Text(texto, style: const TextStyle(fontSize: 16))),
            const SizedBox(width: 8),
            FilledButton(onPressed: onReintentar, child: const Text('Reintentar')),
          ],
        ),
      ),
    );
  }
}
