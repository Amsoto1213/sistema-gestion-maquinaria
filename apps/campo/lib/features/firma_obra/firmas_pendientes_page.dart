import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../control_diario/control_diario_form.dart';
import 'firma_obra_providers.dart';
import 'firma_obra_repository.dart';
import 'firma_representante_page.dart';

/// Controles sin firma de la obra: el representante firma varios días de una
/// vez. Vienen todos marcados; se quita el que no vaya a firmar.
class FirmasPendientesPage extends ConsumerStatefulWidget {
  const FirmasPendientesPage({super.key, required this.controles});

  final List<ControlSinFirma> controles;

  @override
  ConsumerState<FirmasPendientesPage> createState() => _FirmasPendientesPageState();
}

class _FirmasPendientesPageState extends ConsumerState<FirmasPendientesPage> {
  late final _marcados = {for (final c in widget.controles) c.clientId};
  bool _guardando = false;

  static String _detalle(ControlSinFirma c) => [
        if (c.trabajado != null) '${formatoLectura(c.trabajado!)} ${c.unidad}',
        if (c.lecturaFinal != null) 'final ${formatoLectura(c.lecturaFinal!)}',
        ?c.obra,
      ].join(' · ');

  Future<void> _firmar() async {
    final elegidos = widget.controles.where((c) => _marcados.contains(c.clientId)).toList();
    final firma = await Navigator.of(context).push(MaterialPageRoute<FirmaRepresentante>(
      builder: (_) => FirmaRepresentantePage(
        resumen: [
          for (final c in elegidos)
            [c.fechaLegible, if (c.equipo.isNotEmpty) c.equipo, _detalle(c)].join(' · '),
        ],
      ),
    ));
    if (firma == null || !mounted) return;
    setState(() => _guardando = true);
    await ref.read(firmaObraRepositoryProvider).firmar([for (final c in elegidos) c.clientId], firma);
    if (!mounted) return;
    Navigator.of(context).pop(elegidos.length);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sin firma de la obra')),
      body: ListView(
        padding: const EdgeInsets.all(8),
        children: [
          for (final c in widget.controles)
            CheckboxListTile(
              key: Key('control-${c.clientId}'),
              value: _marcados.contains(c.clientId),
              onChanged: (v) => setState(() {
                v ?? false ? _marcados.add(c.clientId) : _marcados.remove(c.clientId);
              }),
              title: Text([c.fechaLegible, if (c.equipo.isNotEmpty) c.equipo].join(' · '),
                  style: const TextStyle(fontSize: 18)),
              subtitle: Text(_detalle(c), style: const TextStyle(fontSize: 16)),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            height: 52,
            child: FilledButton.icon(
              key: const Key('firmar-pendientes'),
              onPressed: _guardando || _marcados.isEmpty ? null : _firmar,
              icon: const Icon(Icons.draw),
              label: Text('Firmar (${_marcados.length})', style: const TextStyle(fontSize: 18)),
            ),
          ),
        ),
      ),
    );
  }
}
