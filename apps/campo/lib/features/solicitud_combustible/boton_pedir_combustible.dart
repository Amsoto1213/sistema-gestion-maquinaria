import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/datos_campo/asignacion_campo.dart';
import '../../core/providers.dart';
import 'solicitud_combustible_providers.dart';
import 'solicitud_combustible_repository.dart';

/// Botón "Combustible" de la barra superior (HU-16). Siempre en el mismo
/// sitio, a la izquierda de Salir (docs/guia-ui.md §1). Lee la asignación de
/// la caché de `datos_campo`, así funciona sin señal.
class BotonPedirCombustible extends ConsumerWidget {
  const BotonPedirCombustible({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return TextButton.icon(
      key: const Key('pedir-combustible'),
      onPressed: () => _abrir(context, ref),
      // Va en la barra superior: toma el color de sus textos (blanco sobre marino).
      style: TextButton.styleFrom(foregroundColor: Theme.of(context).appBarTheme.foregroundColor),
      icon: const Icon(Icons.local_gas_station),
      label: const Text('Combustible'),
    );
  }

  Future<void> _abrir(BuildContext context, WidgetRef ref) async {
    final datos = await ref.read(datosCampoRepositoryProvider).leerCache();
    final asignacion = AsignacionCampo.desde(datos);
    if (!context.mounted) return;
    final mensajero = ScaffoldMessenger.of(context);
    if (asignacion == null) {
      mensajero.showSnackBar(const SnackBar(
        content: Text('No tiene equipo asignado. Avise a la administradora.'),
      ));
      return;
    }
    final repo = ref.read(solicitudCombustibleRepositoryProvider);
    final ultimo = await repo.ultimoPedidoReciente();
    if (!context.mounted) return;
    final nota = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => HojaPedirCombustible(equipo: asignacion.equipoCodigo, ultimoPedido: ultimo),
    );
    if (nota == null) return;
    final resultado = await repo.pedir(asignacion: asignacion, nota: nota);
    mensajero.showSnackBar(SnackBar(
      content: Text(resultado == EnvioSolicitud.enviada
          ? 'Pedido enviado al encargado de combustible.'
          : 'Pedido guardado. Sale solo cuando haya señal.'),
    ));
  }
}

/// La hoja que sube desde abajo: nota opcional y botón Pedir, fijo abajo.
/// Devuelve la nota (vacía si no escribió nada) o null si cancela.
class HojaPedirCombustible extends StatefulWidget {
  const HojaPedirCombustible({required this.equipo, this.ultimoPedido, super.key});

  final String equipo;
  final DateTime? ultimoPedido;

  @override
  State<HojaPedirCombustible> createState() => _HojaPedirCombustibleState();
}

class _HojaPedirCombustibleState extends State<HojaPedirCombustible> {
  final _nota = TextEditingController();

  @override
  void dispose() {
    _nota.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ultimo = widget.ultimoPedido;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Pedir combustible para ${widget.equipo}',
              style: Theme.of(context).textTheme.titleLarge),
          if (ultimo != null) ...[
            const SizedBox(height: 12),
            Text(
              'Ya pidió a las ${_hora(ultimo)}. Pida otra vez solo si hace falta.',
              key: const Key('aviso-ya-pidio'),
              style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 16),
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _nota,
            maxLines: 2,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Nota (opcional)',
              hintText: 'Ej.: estoy en el K2+300',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  child: const Text('Cancelar'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  key: const Key('confirmar-pedido'),
                  onPressed: () => Navigator.pop(context, _nota.text),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  child: const Text('Pedir'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _hora(DateTime t) {
    final l = t.toLocal();
    return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }
}
