import 'package:flutter/material.dart';

import 'datos_combustible.dart';

/// Elegir la máquina a tanquear (HU-13): pestañas Equipos y Equipos menores,
/// con buscador por código o placa. Sin buscar muestra los de su obra; al
/// buscar, todos (una máquina de otra obra puede pasar a tanquear).
class ElegirEquipoPage extends StatefulWidget {
  const ElegirEquipoPage({required this.datos, super.key});

  final DatosCombustible datos;

  @override
  State<ElegirEquipoPage> createState() => _ElegirEquipoPageState();
}

class _ElegirEquipoPageState extends State<ElegirEquipoPage> {
  final _buscar = TextEditingController();

  @override
  void dispose() {
    _buscar.dispose();
    super.dispose();
  }

  List<EquipoTanqueo> _lista(bool menores) {
    final q = _buscar.text;
    final base = q.trim().isEmpty ? widget.datos.deMiObra() : widget.datos.equipos;
    return [for (final e in base) if (e.esMenor == menores && e.coincide(q)) e];
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('¿A qué equipo?'),
          bottom: const TabBar(tabs: [Tab(text: 'Equipos'), Tab(text: 'Equipos menores')]),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: TextField(
                key: const Key('buscar'),
                controller: _buscar,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  labelText: 'Buscar por código o placa',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            if (widget.datos.bodega case final bodega?)
              ListTile(
                key: const Key('bodega'),
                minVerticalPadding: 14,
                leading: const Icon(Icons.warehouse_outlined, size: 32),
                title: const Text('Bodega', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                subtitle: const Text('Combustible para guardar, sin máquina'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).pop(bodega),
              ),
            const Divider(height: 1),
            Expanded(
              child: TabBarView(children: [_Lista(equipos: _lista(false)), _Lista(equipos: _lista(true))]),
            ),
          ],
        ),
      ),
    );
  }
}

class _Lista extends StatelessWidget {
  const _Lista({required this.equipos});
  final List<EquipoTanqueo> equipos;

  @override
  Widget build(BuildContext context) {
    if (equipos.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No hay equipos con ese código.', style: TextStyle(fontSize: 16)),
        ),
      );
    }
    return ListView.separated(
      itemCount: equipos.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final e = equipos[i];
        return ListTile(
          minVerticalPadding: 14,
          title: Text(e.codigo, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          subtitle: Text([e.tipo, if (e.placa != null) e.placa!, if (e.operadorNombre != null) e.operadorNombre!].join(' · ')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).pop(e),
        );
      },
    );
  }
}
