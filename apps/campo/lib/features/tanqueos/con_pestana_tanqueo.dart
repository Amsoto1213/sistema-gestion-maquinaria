import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'datos_combustible.dart';
import 'inicio_combustible_page.dart';

/// HU-31: al operador o conductor que la administradora autorizó a tanquear
/// le aparece abajo una segunda pestaña, "Tanquear", con la pantalla del
/// encargado (pedidos pendientes, tanqueos de hoy y "Nuevo tanqueo") limitada
/// a las obras de su permiso. Quien no tiene permiso ve su pantalla de siempre,
/// sin pestañas.
///
/// El permiso se lee de la caché de `datos_campo`: funciona sin señal. Se
/// vuelve a leer al cambiar de pestaña y al volver a la app, así un permiso
/// nuevo (o vencido) se nota sin cerrar sesión.
class ConPestanaTanqueo extends ConsumerStatefulWidget {
  const ConPestanaTanqueo({
    super.key,
    required this.inicio,
    required this.tituloInicio,
    required this.iconoInicio,
    this.tanquear,
    this.puedeTanquear,
  });

  /// La pantalla de su rol (control diario o viajes).
  final Widget inicio;
  final String tituloInicio;
  final IconData iconoInicio;

  /// Para pruebas; por defecto la pantalla del encargado.
  final Widget? tanquear;

  /// Para pruebas; por defecto lee la caché de `datos_campo`.
  final Future<bool> Function()? puedeTanquear;

  @override
  ConsumerState<ConPestanaTanqueo> createState() => _ConPestanaTanqueoState();
}

class _ConPestanaTanqueoState extends ConsumerState<ConPestanaTanqueo> {
  late final AppLifecycleListener _app;
  bool _puede = false;
  int _pestana = 0;

  /// La pestaña de tanqueo se construye la primera vez que se abre: así quien
  /// no la usa no consulta pedidos ni equipos de más.
  bool _tanqueoAbierto = false;

  @override
  void initState() {
    super.initState();
    _revisar();
    _app = AppLifecycleListener(onResume: _revisar);
  }

  @override
  void dispose() {
    _app.dispose();
    super.dispose();
  }

  Future<bool> _leerPermiso() async {
    final propia = widget.puedeTanquear;
    if (propia != null) return propia();
    final datos = await ref.read(datosCampoRepositoryProvider).leerCache();
    return DatosCombustible.puedeTanquearAparte(datos);
  }

  Future<void> _revisar() async {
    final puede = await _leerPermiso();
    if (!mounted || puede == _puede) return;
    setState(() {
      _puede = puede;
      // Si le quitaron el permiso estando en Tanquear, vuelve a su pantalla.
      if (!puede) {
        _pestana = 0;
        _tanqueoAbierto = false;
      }
    });
  }

  void _elegir(int i) {
    setState(() {
      _pestana = i;
      if (i == 1) _tanqueoAbierto = true;
    });
    _revisar();
  }

  @override
  Widget build(BuildContext context) {
    if (!_puede) return widget.inicio;
    return Scaffold(
      body: IndexedStack(
        index: _pestana,
        children: [
          widget.inicio,
          if (_tanqueoAbierto) widget.tanquear ?? const InicioCombustiblePage(titulo: 'Tanquear') else const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        key: const Key('pestanas'),
        selectedIndex: _pestana,
        onDestinationSelected: _elegir,
        destinations: [
          NavigationDestination(icon: Icon(widget.iconoInicio), label: widget.tituloInicio),
          const NavigationDestination(
            key: Key('pestana-tanquear'),
            icon: Icon(Icons.local_gas_station_outlined),
            selectedIcon: Icon(Icons.local_gas_station),
            label: 'Tanquear',
          ),
        ],
      ),
    );
  }
}
