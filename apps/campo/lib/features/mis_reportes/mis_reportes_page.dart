import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../correccion/dialogo_correccion.dart';
import 'mi_reporte.dart';
import 'mis_reportes_repository.dart';

IconData _icono(TipoReporte t) => switch (t) {
      TipoReporte.controlDiario => Icons.assignment_outlined,
      TipoReporte.preoperacional => Icons.fact_check_outlined,
      TipoReporte.viaje => Icons.local_shipping_outlined,
      TipoReporte.tanqueo => Icons.local_gas_station_outlined,
    };

Color _color(EstadoMiReporte e) => switch (e) {
      EstadoMiReporte.enviado => Colors.green.shade800,
      EstadoMiReporte.anulado => Colors.grey.shade700,
      _ => Colors.orange.shade900,
    };

/// HU-40: lo que la persona ha reportado, del más nuevo al más viejo. Toca uno
/// para verlo completo y pedir que lo corrijan.
class MisReportesPage extends ConsumerStatefulWidget {
  const MisReportesPage({super.key});

  @override
  ConsumerState<MisReportesPage> createState() => _MisReportesPageState();
}

class _MisReportesPageState extends ConsumerState<MisReportesPage> {
  List<MiReporte>? _reportes;
  bool _sinSenal = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final r = await ref.read(misReportesRepositoryProvider).obtener();
    if (!mounted) return;
    setState(() {
      _reportes = r.reportes;
      _sinSenal = r.sinSenal;
    });
  }

  Future<void> _abrir(MiReporte r) async {
    final pidio = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => MiReportePage(reporte: r)));
    if (pidio == true && mounted) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final reportes = _reportes;
    return Scaffold(
      appBar: AppBar(title: const Text('Mis reportes')),
      body: reportes == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _cargar,
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: reportes.length + 1,
                itemBuilder: (context, i) => i == 0 ? _encabezado(reportes.isEmpty) : _fila(reportes[i - 1]),
              ),
            ),
    );
  }

  Widget _encabezado(bool vacio) {
    final texto = _sinSenal
        ? (vacio ? 'Sin señal. Conéctese para ver sus reportes.' : 'Sin señal. Esto es lo último que se guardó.')
        : (vacio ? 'Aún no tiene reportes.' : 'Los de los últimos 60 días. Toque uno para verlo o pedir corrección.');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Text(texto, key: const Key('mis-reportes-aviso'), style: const TextStyle(fontSize: 16, color: Colors.black54)),
    );
  }

  Widget _fila(MiReporte r) {
    return ListTile(
      key: Key('reporte-${r.clientId}'),
      leading: Icon(_icono(r.tipo), size: 30),
      title: Text([r.tipo.etiqueta, ?r.equipo].join(' · '), style: const TextStyle(fontSize: 18)),
      subtitle: Text.rich(
        TextSpan(children: [
          TextSpan(text: [r.fechaLegible, if (r.resumen.isNotEmpty) r.resumen].join(' · ')),
          TextSpan(text: '\n${r.textoEstado}', style: TextStyle(color: _color(r.estado))),
        ]),
        style: const TextStyle(fontSize: 16),
      ),
      isThreeLine: true,
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _abrir(r),
    );
  }
}

/// Un reporte completo, con el botón fijo abajo para pedir la corrección.
/// Devuelve true si la pidió.
class MiReportePage extends ConsumerWidget {
  const MiReportePage({super.key, required this.reporte});

  final MiReporte reporte;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = reporte;
    return Scaffold(
      appBar: AppBar(title: Text(r.tipo.etiqueta)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(r.textoEstado,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: _color(r.estado))),
          const SizedBox(height: 8),
          for (final (etiqueta, valor) in r.detalle)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(etiqueta, style: const TextStyle(fontSize: 14, color: Colors.black54)),
                  Text(valor, style: const TextStyle(fontSize: 20)),
                ],
              ),
            ),
        ],
      ),
      bottomNavigationBar: !r.puedePedir
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  height: 56,
                  child: FilledButton(
                    key: const Key('pedir-correccion'),
                    onPressed: () async {
                      final pidio = await abrirDialogoCorreccion(
                        context,
                        (nota) => ref.read(misReportesRepositoryProvider).pedirCorreccion(r, nota),
                        ejemplo: r.tipo.ejemplo,
                      );
                      if (pidio && context.mounted) Navigator.of(context).pop(true);
                    },
                    child: const Text('Pedir corrección', style: TextStyle(fontSize: 18)),
                  ),
                ),
              ),
            ),
    );
  }
}
