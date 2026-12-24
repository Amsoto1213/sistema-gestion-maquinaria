import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/datos_campo/asignacion_campo.dart';
import '../../core/providers.dart';
import '../control_diario/fecha_colombia.dart';
import 'novedades_repository.dart';
import 'reportar_novedad_page.dart';

Color _color(EstadoNovedad e) => switch (e) {
      EstadoNovedad.bloqueada || EstadoNovedad.noSeEnvio => Colors.red.shade800,
      EstadoNovedad.corregida || EstadoNovedad.resuelta => Colors.green.shade800,
      EstadoNovedad.descartada => Colors.grey.shade700,
      _ => Colors.orange.shade900,
    };

/// `23/12/2026 · 2:05 p. m.`, en hora de Colombia.
String _cuando(DateTime t) {
  final c = instanteColombia(t);
  final h = c.hour % 12 == 0 ? 12 : c.hour % 12;
  return '${fechaColombiaLegible(t)} · $h:${c.minute.toString().padLeft(2, '0')} ${c.hour < 12 ? 'a. m.' : 'p. m.'}';
}

/// HU-41: lo que la persona ha reportado y qué decidió la administradora, con
/// "Reportar novedad" fijo abajo.
class NovedadesPage extends ConsumerStatefulWidget {
  const NovedadesPage({super.key});

  @override
  ConsumerState<NovedadesPage> createState() => _NovedadesPageState();
}

class _NovedadesPageState extends ConsumerState<NovedadesPage> {
  List<MiNovedad>? _novedades;
  AsignacionCampo? _asignacion;
  bool _sinSenal = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final asignacion = AsignacionCampo.desde(await ref.read(datosCampoRepositoryProvider).leerCache());
    // El botón no espera a la red.
    if (mounted) setState(() => _asignacion = asignacion);
    if (!mounted) return;
    final r = await ref.read(novedadesRepositoryProvider).obtener();
    if (!mounted) return;
    setState(() {
      _novedades = r.novedades;
      _sinSenal = r.sinSenal;
    });
  }

  Future<void> _reportar() async {
    final a = _asignacion;
    if (a == null) return;
    final enviada = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => ReportarNovedadPage(asignacion: a)));
    if (enviada == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(enviada ? 'Novedad enviada a la administradora.' : 'Novedad guardada. Sale sola cuando haya señal.'),
    ));
    await _cargar();
  }

  Future<void> _reintentar() async {
    await ref.read(novedadesRepositoryProvider).reintentarFallidos();
    if (mounted) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final novedades = _novedades;
    return Scaffold(
      appBar: AppBar(title: const Text('Novedades')),
      body: novedades == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _cargar,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Text(_encabezado(novedades.isEmpty), style: const TextStyle(fontSize: 16, color: Colors.black54)),
                  ),
                  for (final n in novedades) _fila(n),
                  if (novedades.any((n) => n.estado == EstadoNovedad.noSeEnvio))
                    TextButton(onPressed: _reintentar, child: const Text('Reintentar las que no se enviaron')),
                ],
              ),
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: SizedBox(
            height: 56,
            child: FilledButton.icon(
              key: const Key('reportar-novedad'),
              onPressed: _asignacion == null ? null : _reportar,
              icon: const Icon(Icons.report_problem_outlined),
              label: const Text('Reportar novedad', style: TextStyle(fontSize: 18)),
            ),
          ),
        ),
      ),
    );
  }

  String _encabezado(bool vacio) {
    if (_asignacion == null) return 'No tiene equipo asignado. Hable con la administradora.';
    if (_sinSenal) return 'Sin señal. Puede reportar igual: sale cuando haya señal.';
    return vacio
        ? '¿Un daño o un inconveniente? Repórtelo aquí cuando pase.'
        : 'Las de los últimos 60 días.';
  }

  Widget _fila(MiNovedad n) {
    return ListTile(
      key: Key('novedad-${n.clientId}'),
      leading: Icon(n.tipo == TipoNovedad.dano ? Icons.build_outlined : Icons.info_outline, size: 30),
      title: Text(n.descripcion, style: const TextStyle(fontSize: 18)),
      subtitle: Text.rich(
        TextSpan(children: [
          TextSpan(text: [?n.equipo, _cuando(n.cuando)].join(' · ')),
          TextSpan(text: '\n${n.textoEstado}', style: TextStyle(color: _color(n.estado))),
        ]),
        style: const TextStyle(fontSize: 16),
      ),
    );
  }
}
