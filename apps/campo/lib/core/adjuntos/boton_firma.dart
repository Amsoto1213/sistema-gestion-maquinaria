import 'package:flutter/material.dart';

/// Botón de una firma, igual en todas las pantallas. Sin firmar va lleno en el
/// color de la marca: un botón pálido o solo con borde se ve apagado bajo el
/// sol. Ya firmado queda con borde y chulo verdes.
class BotonFirma extends StatelessWidget {
  const BotonFirma({
    super.key,
    required this.firmado,
    required this.texto,
    required this.onPressed,
    this.textoFirmado = 'Firmado (cambiar)',
  });

  final bool firmado;
  final String texto;
  final String textoFirmado;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    const letra = TextStyle(fontSize: 18);
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: firmado
          ? OutlinedButton.icon(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.green.shade900,
                side: BorderSide(color: Colors.green.shade800, width: 2),
              ),
              icon: const Icon(Icons.check),
              label: Text(textoFirmado, style: letra),
            )
          : FilledButton.icon(
              onPressed: onPressed,
              icon: const Icon(Icons.draw),
              label: Text(texto, style: letra),
            ),
    );
  }
}
