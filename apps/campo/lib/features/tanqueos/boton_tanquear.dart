import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'datos_combustible.dart';
import 'inicio_combustible_page.dart';

/// HU-31: botón "Tanquear" para el operador o conductor que la administradora
/// autorizó. Abre la pantalla del encargado con los equipos y pedidos de sus
/// obras. Aparece a la izquierda de "Combustible": como la barra se alinea a
/// la derecha, no mueve los botones que siempre están (docs/guia-ui.md §1).
/// Lee la caché de `datos_campo`: funciona sin señal.
class BotonTanquear extends ConsumerStatefulWidget {
  const BotonTanquear({super.key});

  @override
  ConsumerState<BotonTanquear> createState() => _BotonTanquearState();
}

class _BotonTanquearState extends ConsumerState<BotonTanquear> {
  bool _puede = false;

  @override
  void initState() {
    super.initState();
    _revisar();
  }

  Future<void> _revisar() async {
    final datos = await ref.read(datosCampoRepositoryProvider).leerCache();
    if (!mounted) return;
    setState(() => _puede = DatosCombustible.puedeTanquearAparte(datos));
  }

  @override
  Widget build(BuildContext context) {
    if (!_puede) return const SizedBox.shrink();
    return TextButton.icon(
      key: const Key('tanquear'),
      onPressed: () async {
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const InicioCombustiblePage()));
        // Al volver, el permiso pudo cambiar (la pantalla refresca datos_campo).
        await _revisar();
      },
      icon: const Icon(Icons.local_gas_station_outlined),
      label: const Text('Tanquear'),
    );
  }
}
