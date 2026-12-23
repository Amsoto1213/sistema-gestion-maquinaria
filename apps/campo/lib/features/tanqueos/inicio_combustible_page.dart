import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../inicio/cerrar_sesion.dart';
import '../viajes/viaje_form_page.dart' show horaCorta;
import 'datos_combustible.dart';
import 'elegir_equipo_page.dart';
import 'tanqueo_form_page.dart';
import 'tanqueo_providers.dart';
import 'tanqueo_repository.dart';

/// Inicio del encargado de combustible: pedidos pendientes (HU-14), tanqueos
/// de hoy con el total de galones y "Nuevo tanqueo" fijo abajo (HU-13). Todo
/// sale de la base local: funciona sin señal.
class InicioCombustiblePage extends ConsumerStatefulWidget {
  const InicioCombustiblePage({super.key, this.titulo = 'Combustible'});

  /// "Combustible" para el encargado; "Tanquear" en la pestaña del operador o
  /// conductor con permiso (HU-31).
  final String titulo;

  @override
  ConsumerState<InicioCombustiblePage> createState() => _InicioCombustiblePageState();
}

class _InicioCombustiblePageState extends ConsumerState<InicioCombustiblePage> {
  StreamSubscription<List<ConnectivityResult>>? _red;
  StreamSubscription<void>? _cache;
  bool _cargando = true;
  DatosCombustible? _datos;
  List<TanqueoDeHoy> _todos = const [];
  List<TanqueoDeHoy> _hoy = const [];

  @override
  void initState() {
    super.initState();
    _cargar(conRed: true);
    // Una máquina recién autorizada sale sin cerrar la pantalla.
    _cache = ref.read(datosCampoRepositoryProvider).alCambiar().listen((_) => _cargar());
    _red = Connectivity().onConnectivityChanged.listen((estados) {
      if (estados.any((e) => e != ConnectivityResult.none)) _cargar(conRed: true);
    });
  }

  @override
  void dispose() {
    _red?.cancel();
    _cache?.cancel();
    super.dispose();
  }

  Future<void> _cargar({bool conRed = false}) async {
    final repo = ref.read(tanqueoRepositoryProvider);
    // Primero lo pendiente, así la lista de pedidos que trae el servidor ya
    // viene sin los que atendió este celular.
    if (conRed) await repo.intentarEnviar();
    final repoDatos = ref.read(datosCampoRepositoryProvider);
    final datos = conRed ? await repoDatos.obtener() : await repoDatos.leerCache();
    final todos = await repo.todos();
    final hoy = await repo.deHoy();
    if (!mounted) return;
    setState(() {
      _datos = DatosCombustible.desde(datos);
      _todos = todos;
      _hoy = hoy;
      _cargando = false;
    });
  }

  Future<void> _tanquear([EquipoTanqueo? equipo]) async {
    final d = _datos;
    if (d == null) return;
    final e = equipo ??
        await Navigator.of(context).push<EquipoTanqueo>(MaterialPageRoute(builder: (_) => ElegirEquipoPage(datos: d)));
    if (e == null || !mounted) return;
    final guardado = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => TanqueoFormPage(equipo: e, despachadoPor: d.perfilId, campos: d.camposDe(e), obras: d.obras)),
    );
    await _cargar();
    if (guardado == true && mounted) {
      final ultimo = _hoy.isEmpty ? null : _hoy.first;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ultimo?.enviado == true ? 'Tanqueo enviado.' : 'Tanqueo guardado. Se está enviando; sin señal, sale solo.'),
      ));
      // Lo que siga subiendo por detrás: al terminar, la lista lo dice.
      if (ultimo?.enviado != true) {
        await ref.read(tanqueoRepositoryProvider).intentarEnviar();
        if (mounted) await _cargar();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.titulo),
        actions: [
          IconButton(
            onPressed: () => cerrarSesionSegura(context, ref),
            icon: const Icon(Icons.logout),
            tooltip: 'Salir',
          ),
        ],
      ),
      body: _cuerpo(),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: SizedBox(
            height: 56,
            child: FilledButton.icon(
              key: const Key('nuevo-tanqueo'),
              onPressed: _cargando || _datos == null ? null : () => _tanquear(),
              icon: const Icon(Icons.local_gas_station),
              label: const Text('Nuevo tanqueo', style: TextStyle(fontSize: 18)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cuerpo() {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    final d = _datos;
    if (d == null) {
      return const Center(child: Text('Sin datos. Conéctese a internet.', style: TextStyle(fontSize: 18)));
    }
    final pendientes = pendientesSinAtender(d.solicitudes, _todos);
    final galones = _hoy.fold(0.0, (s, t) => s + t.galones);
    final ahora = DateTime.now();
    return RefreshIndicator(
      onRefresh: () => _cargar(conRed: true),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (d.obraNombre.isNotEmpty)
            Text(d.obraNombre, style: const TextStyle(fontSize: 16, color: Colors.black54)),
          const SizedBox(height: 8),
          Text(
            pendientes.isEmpty ? 'Sin pedidos pendientes' : 'Pedidos pendientes (${pendientes.length})',
            key: const Key('titulo-pedidos'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          for (final s in pendientes)
            () {
              final e = d.equipo(s.equipoId);
              return Card(
                color: Colors.orange.shade50,
                child: ListTile(
                  key: Key('pedido-${s.clientId}'),
                  leading: const Icon(Icons.local_gas_station, color: Colors.orange, size: 32),
                  title: Text(e?.codigo ?? 'Equipo', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  subtitle: Text([
                    if (e?.operadorNombre != null) e!.operadorNombre!,
                    'hace ${haceCuanto(s.capturadoEn, ahora)}',
                    if (s.nota != null && s.nota!.isNotEmpty) '“${s.nota}”',
                  ].join(' · ')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: e == null ? null : () => _tanquear(e),
                ),
              );
            }(),
          const SizedBox(height: 16),
          Text('Hoy: ${_hoy.length} tanqueo${_hoy.length == 1 ? '' : 's'} · ${formatoGalones(galones)} gal',
              style: const TextStyle(fontSize: 18)),
          for (final t in _hoy)
            ListTile(
              leading: Icon(
                t.enviado ? Icons.cloud_done : (t.fallido ? Icons.error : Icons.cloud_upload),
                color: t.enviado ? Colors.green : (t.fallido ? Colors.red : Colors.orange),
              ),
              title: Text('${t.equipoId == null ? 'Bodega' : d.equipo(t.equipoId!)?.codigo ?? 'Equipo'} · ${formatoGalones(t.galones)} gal'),
              subtitle: Text('${horaCorta(t.capturadoEn)} · ${t.enviado ? 'Enviado' : (t.fallido ? 'No se pudo enviar' : 'Sin enviar (espera señal)')}'),
            ),
          if (_hoy.any((t) => t.fallido))
            TextButton(
              onPressed: () async {
                await ref.read(tanqueoRepositoryProvider).reintentarFallidos();
                await _cargar();
              },
              child: const Text('Reintentar los que no se enviaron'),
            ),
        ],
      ),
    );
  }
}

/// "5 min", "2 h", "1 día".
String haceCuanto(DateTime desde, DateTime ahora) {
  final d = ahora.difference(desde);
  if (d.inMinutes < 60) return '${d.inMinutes < 1 ? 1 : d.inMinutes} min';
  if (d.inHours < 24) return '${d.inHours} h';
  return '${d.inDays} día${d.inDays == 1 ? '' : 's'}';
}
