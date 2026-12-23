import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../mis_reportes/mis_reportes_page.dart';
import '../novedades/novedades_page.dart';
import '../novedades/novedades_repository.dart';
import 'datos_combustible.dart';
import 'inicio_combustible_page.dart';

/// HU-31: al operador o conductor que la administradora autorizó a tanquear
/// le aparece abajo una segunda pestaña, "Tanquear", con la pantalla del
/// encargado (pedidos pendientes, tanqueos de hoy y "Nuevo tanqueo") limitada
/// a las obras de su permiso. Quien no tiene permiso no ve esa pestaña.
///
/// "Mis reportes" (HU-40) sale siempre, de última: lo que esa persona ha hecho,
/// para pedir una corrección.
///
/// "Novedades" (HU-41) sale a quien tiene máquina: reporta un daño o un
/// inconveniente y ve qué decidió la administradora. Si ella bloqueó la máquina,
/// el aviso queda fijo abajo en todas las pestañas.
///
/// El permiso se lee de la caché de `datos_campo`: funciona sin señal. Con la
/// app abierta, la pestaña aparece (o se va) sola: se pregunta al servidor al
/// volver a la app, al volver la señal y cada minuto, y se vuelve a leer cada
/// vez que la caché cambia.
class ConPestanaTanqueo extends ConsumerStatefulWidget {
  const ConPestanaTanqueo({
    super.key,
    required this.inicio,
    required this.tituloInicio,
    required this.iconoInicio,
    this.tanquear,
    this.misReportes,
    this.conNovedades = true,
    this.novedades,
    this.leerBloqueo,
    this.puedeTanquear,
    this.cambios,
    this.traer,
  });

  /// La pantalla de su rol (control diario o viajes).
  final Widget inicio;
  final String tituloInicio;
  final IconData iconoInicio;

  /// Para pruebas; por defecto la pantalla del encargado.
  final Widget? tanquear;

  /// Para pruebas; por defecto la lista de sus reportes.
  final Widget? misReportes;

  /// El encargado de combustible no tiene máquina: no lleva la pestaña.
  final bool conNovedades;

  /// Para pruebas; por defecto la lista de sus novedades.
  final Widget? novedades;

  /// Para pruebas; por defecto lo último que trajo `mis_novedades`.
  final Future<BloqueoEquipo?> Function()? leerBloqueo;

  /// Para pruebas; por defecto lee la caché de `datos_campo`.
  final Future<bool> Function()? puedeTanquear;

  /// Para pruebas; por defecto avisa cuando cambia la caché de `datos_campo`.
  final Stream<void>? cambios;

  /// Para pruebas; por defecto trae `datos_campo` si cambiaron los permisos.
  final Future<void> Function({required bool completo})? traer;

  static const cadaCuanto = Duration(minutes: 1);

  @override
  ConsumerState<ConPestanaTanqueo> createState() => _ConPestanaTanqueoState();
}

enum _Pestana { inicio, tanquear, novedades, misReportes }

class _ConPestanaTanqueoState extends ConsumerState<ConPestanaTanqueo> {
  late final AppLifecycleListener _app;
  StreamSubscription<void>? _cache;
  StreamSubscription<List<ConnectivityResult>>? _red;
  Timer? _reloj;
  bool _trayendo = false;
  String? _huella;
  bool _puede = false;
  BloqueoEquipo? _bloqueo;
  _Pestana _pestana = _Pestana.inicio;

  /// La pestaña de tanqueo se construye la primera vez que se abre: así quien
  /// no la usa no consulta pedidos ni equipos de más.
  bool _tanqueoAbierto = false;

  @override
  void initState() {
    super.initState();
    _revisar();
    _cache = (widget.cambios ?? ref.read(datosCampoRepositoryProvider).alCambiar()).listen((_) => _revisar());
    _red = Connectivity().onConnectivityChanged.listen((estados) {
      if (estados.any((e) => e != ConnectivityResult.none)) _preguntar(completo: true);
    });
    _app = AppLifecycleListener(
      onResume: () {
        _revisar();
        _preguntar(completo: true);
        _arrancarReloj();
      },
      // Guardada en el bolsillo no gasta datos ni batería.
      onPause: () => _reloj?.cancel(),
    );
    _arrancarReloj();
    _preguntar(completo: false);
  }

  @override
  void dispose() {
    _app.dispose();
    _reloj?.cancel();
    _cache?.cancel();
    _red?.cancel();
    super.dispose();
  }

  void _arrancarReloj() {
    _reloj?.cancel();
    _reloj = Timer.periodic(ConPestanaTanqueo.cadaCuanto, (_) => _preguntar(completo: false));
  }

  /// Le pregunta al servidor. Sin señal no pasa nada: sigue lo guardado.
  Future<void> _preguntar({required bool completo}) async {
    if (_trayendo) return;
    _trayendo = true;
    try {
      await (widget.traer ?? _traer)(completo: completo);
    } catch (_) {
      // Se vuelve a intentar en un minuto.
    } finally {
      _trayendo = false;
    }
  }

  Future<void> _traer({required bool completo}) async {
    if (widget.conNovedades) {
      try {
        await ref.read(novedadesRepositoryProvider).refrescar();
      } catch (_) {
        // Sin señal o el servidor aún no la tiene: lo demás sigue igual.
      }
    }
    final repo = ref.read(datosCampoRepositoryProvider);
    final huella = await repo.huellaPermisosTanqueo().timeout(const Duration(seconds: 15));
    if (completo || huella != _huella) await repo.refrescar().timeout(const Duration(seconds: 30));
    // Solo se da por vista cuando los datos llegaron; si no, se reintenta.
    _huella = huella;
  }

  Future<bool> _leerPermiso() async {
    final propia = widget.puedeTanquear;
    if (propia != null) return propia();
    final datos = await ref.read(datosCampoRepositoryProvider).leerCache();
    return DatosCombustible.puedeTanquearAparte(datos);
  }

  Future<BloqueoEquipo?> _leerBloqueo() async {
    if (!widget.conNovedades) return null;
    return (widget.leerBloqueo ?? ref.read(novedadesRepositoryProvider).bloqueo)();
  }

  Future<void> _revisar() async {
    final puede = await _leerPermiso();
    final bloqueo = await _leerBloqueo();
    if (!mounted) return;
    if (puede == _puede && bloqueo?.equipo == _bloqueo?.equipo && bloqueo?.motivo == _bloqueo?.motivo) return;
    setState(() {
      _bloqueo = bloqueo;
      _puede = puede;
      // Si le quitaron el permiso estando en Tanquear, vuelve a su pantalla.
      if (!puede) {
        if (_pestana == _Pestana.tanquear) _pestana = _Pestana.inicio;
        _tanqueoAbierto = false;
      }
    });
  }

  List<_Pestana> get _pestanas => [
        _Pestana.inicio,
        if (_puede) _Pestana.tanquear,
        if (widget.conNovedades) _Pestana.novedades,
        _Pestana.misReportes,
      ];

  void _elegir(int i) {
    setState(() {
      _pestana = _pestanas[i];
      if (_pestana == _Pestana.tanquear) _tanqueoAbierto = true;
    });
    _revisar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _pestana.index,
        children: [
          widget.inicio,
          if (_tanqueoAbierto) widget.tanquear ?? const InicioCombustiblePage(titulo: 'Tanquear') else const SizedBox.shrink(),
          // Se arman cada vez que las abre: así traen lo último.
          if (_pestana == _Pestana.novedades) widget.novedades ?? const NovedadesPage() else const SizedBox.shrink(),
          if (_pestana == _Pestana.misReportes) widget.misReportes ?? const MisReportesPage() else const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_bloqueo case final b?) _AvisoBloqueo(bloqueo: b),
          _barra(),
        ],
      ),
    );
  }

  Widget _barra() => NavigationBar(
        key: const Key('pestanas'),
        selectedIndex: _pestanas.indexOf(_pestana),
        onDestinationSelected: _elegir,
        destinations: [
          NavigationDestination(icon: Icon(widget.iconoInicio), label: widget.tituloInicio),
          if (_puede)
            const NavigationDestination(
              key: Key('pestana-tanquear'),
              icon: Icon(Icons.local_gas_station_outlined),
              selectedIcon: Icon(Icons.local_gas_station),
              label: 'Tanquear',
            ),
          if (widget.conNovedades)
            const NavigationDestination(
              key: Key('pestana-novedades'),
              icon: Icon(Icons.report_problem_outlined),
              selectedIcon: Icon(Icons.report_problem),
              label: 'Novedades',
            ),
          const NavigationDestination(
            key: Key('pestana-mis-reportes'),
            icon: Icon(Icons.list_alt_outlined),
            selectedIcon: Icon(Icons.list_alt),
            label: 'Mis reportes',
          ),
        ],
      );
}

/// La administradora bloqueó la máquina: fijo sobre las pestañas.
class _AvisoBloqueo extends StatelessWidget {
  const _AvisoBloqueo({required this.bloqueo});

  final BloqueoEquipo bloqueo;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('aviso-bloqueo'),
      width: double.infinity,
      color: Colors.red.shade800,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Equipo ${bloqueo.equipo} bloqueado. No lo opere.',
              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
          Text(bloqueo.motivo,
              maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 16)),
        ],
      ),
    );
  }
}
