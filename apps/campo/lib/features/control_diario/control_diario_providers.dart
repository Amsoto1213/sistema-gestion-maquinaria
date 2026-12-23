import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/cola/segundo_plano.dart';
import '../../core/providers.dart';
import '../../core/supabase/supabase_config.dart';
import 'reporte_diario_repository.dart';

final reporteDiarioRepositoryProvider = Provider<ReporteDiarioRepository>((ref) {
  return ReporteDiarioRepository(
    cola: ref.watch(colaSalidaRepositoryProvider),
    adjuntos: ref.watch(adjuntosRepositoryProvider),
    vaciarCola: () => ref.read(enviadorColaProvider).vaciar(),
    programarEnvio: programarEnvioEnSegundoPlano,
    pedirCorreccionRemoto: (clientId, nota) async {
      try {
        await supabase.rpc('pedir_correccion', params: {'p_client_id': clientId, 'p_nota': nota});
      } on PostgrestException catch (e) {
        // Mensaje del servidor en español (no es de hoy, nota vacía…).
        throw CorreccionRechazada(e.message);
      }
    },
    // RLS: el operador solo ve los suyos, así que basta filtrar por fecha.
    consultarRemoto: (fecha) => supabase
        .from('reportes_diarios')
        .select()
        .eq('fecha', fecha)
        .neq('estado', 'anulado')
        .order('capturado_en', ascending: false)
        .limit(1)
        .maybeSingle(),
  );
});
