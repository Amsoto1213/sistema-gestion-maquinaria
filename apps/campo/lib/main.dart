import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/cola/escucha_red.dart';
import 'core/cola/segundo_plano.dart';
import 'core/supabase/supabase_config.dart';
import 'core/tema/tema.dart';
import 'features/inicio/app_router_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await inicializarSupabase();
  try {
    await iniciarSegundoPlano();
  } catch (_) {
    // Sin la tarea de fondo la app sigue enviando al abrir y al volver la red.
  }
  runApp(const ProviderScope(child: CampoApp()));
}

class CampoApp extends ConsumerWidget {
  const CampoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(escuchaRedProvider);
    return MaterialApp(
      title: 'H&N Maquinaria',
      debugShowCheckedModeBanner: false,
      // Solo tema claro, aunque el celular esté en modo oscuro (docs/guia-ui.md §4).
      theme: temaHyn(),
      themeMode: ThemeMode.light,
      home: const AppRouterGate(),
    );
  }
}
