import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/datos_campo/datos_campo_repository.dart';
import '../../core/notificaciones/notificaciones.dart';
import '../../core/providers.dart';
import '../login/login_page.dart';
import '../preoperacional/preoperacional_page.dart';
import 'destino.dart';
import '../control_diario/control_diario_page.dart';
import 'pantalla_simple.dart';
import '../tanqueos/con_pestana_tanqueo.dart';
import '../tanqueos/inicio_combustible_page.dart';
import '../viajes/inicio_conductor_page.dart';

/// Decide, al abrir la app, si manda a Login o a la pantalla del rol.
/// Con sesión previa y sin red, usa lo último guardado en caché (HU-01:
/// "con sesión previa y sin red, entra con la sesión y los datos en caché").
class AppRouterGate extends ConsumerStatefulWidget {
  const AppRouterGate({super.key});

  @override
  ConsumerState<AppRouterGate> createState() => _AppRouterGateState();
}

class _AppRouterGateState extends ConsumerState<AppRouterGate> {
  late Future<Destino> _destino;

  @override
  void initState() {
    super.initState();
    _destino = _resolver();
  }

  Future<Destino> _resolver() async {
    final auth = ref.read(authRepositoryProvider);
    if (!auth.haySesion) return Destino.login;
    final datos = await ref.read(datosCampoRepositoryProvider).obtener();
    final destino = decidirDestino(haySesion: true, rol: DatosCampoRepository.rolDe(datos));
    // Para avisar si un reporte no se pudo enviar. No se espera: la pantalla
    // abre igual, con o sin permiso.
    if (destino != Destino.panelAdmin && destino != Destino.sinDatosSinSenal) {
      unawaited(pedirPermisoNotificaciones());
    }
    return destino;
  }

  void _reintentar() => setState(() => _destino = _resolver());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Destino>(
      future: _destino,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        switch (snapshot.data!) {
          case Destino.login:
            return const LoginPage();
          case Destino.controlDiario:
            return const ConPestanaTanqueo(
              inicio: ControlDiarioPage(),
              tituloInicio: 'Control diario',
              iconoInicio: Icons.assignment_outlined,
            );
          case Destino.conductor:
            return const ConPestanaTanqueo(
              inicio: InicioConductorPage(),
              tituloInicio: 'Viajes',
              iconoInicio: Icons.local_shipping_outlined,
            );
          case Destino.combustible:
            return const ConPestanaTanqueo(
              inicio: InicioCombustiblePage(),
              tituloInicio: 'Combustible',
              iconoInicio: Icons.local_gas_station_outlined,
              conNovedades: false,
            );
          case Destino.panelAdmin:
            return const PantallaSimple(
              titulo: 'Panel web',
              mensaje:
                  'Entre al panel desde un computador: esta app es para el equipo de campo.',
            );
          case Destino.mecanico:
            return const ConPestanaTanqueo(
              inicio: PreoperacionalPage(pideCombustible: false),
              tituloInicio: 'Preoperacional',
              iconoInicio: Icons.fact_check_outlined,
            );
          case Destino.actualizar:
            return const PantallaSimple(
              titulo: 'Actualice la app',
              mensaje: 'Esta versión no tiene su pantalla.\nInstale la más nueva o hable con la administradora.',
            );
          case Destino.sinDatosSinSenal:
            return Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Sin señal: no hay datos guardados.\nConéctese a internet para iniciar.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 18),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _reintentar,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ),
              ),
            );
        }
      },
    );
  }
}
