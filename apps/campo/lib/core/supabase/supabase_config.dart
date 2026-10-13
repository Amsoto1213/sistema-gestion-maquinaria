import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/config.dart';

/// Inicializa el cliente de Supabase una sola vez, al arrancar la app.
Future<void> inicializarSupabase() async {
  await Supabase.initialize(
    url: Config.supabaseUrl,
    publishableKey: Config.supabasePublishableKey,
    // Con sesión previa y sin red, supabase_flutter conserva la sesión
    // guardada aunque no pueda renovarla (HU-01: entra con lo que tenía).
    authOptions: const FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
    ),
  );
}

/// Atajo al cliente ya inicializado.
SupabaseClient get supabase => Supabase.instance.client;
