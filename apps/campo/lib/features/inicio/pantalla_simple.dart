import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'cerrar_sesion.dart';

/// Pantalla de un solo mensaje, con botón de salir. Para los roles sin
/// formulario todavía (HU-01: "los demás roles ven 'próximamente'") y para
/// el conductor/encargado/mecánico/admin mientras llegan sus historias.
class PantallaSimple extends ConsumerWidget {
  const PantallaSimple({required this.titulo, required this.mensaje, super.key});

  final String titulo;
  final String mensaje;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: Text(titulo),
        actions: [
          IconButton(
            onPressed: () => cerrarSesionSegura(context, ref),
            icon: const Icon(Icons.logout),
            tooltip: 'Salir',
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            mensaje,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18),
          ),
        ),
      ),
    );
  }
}
