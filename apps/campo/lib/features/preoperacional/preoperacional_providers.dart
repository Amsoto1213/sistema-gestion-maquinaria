import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cola/segundo_plano.dart';
import '../../core/providers.dart';
import '../../core/supabase/supabase_config.dart';
import 'preoperacional_repository.dart';

final preoperacionalRepositoryProvider = Provider<PreoperacionalRepository>((ref) {
  return PreoperacionalRepository(
    cola: ref.watch(colaSalidaRepositoryProvider),
    vaciarCola: () => ref.read(enviadorColaProvider).vaciar(),
    adjuntos: ref.watch(adjuntosRepositoryProvider),
    programarEnvio: programarEnvioEnSegundoPlano,
    // RLS: el operador solo ve los suyos.
    consultarRemoto: (fecha, equipoId) => supabase
        .from('preoperacionales')
        .select('concepto, estado, vobo_en, liberado_en, '
            'preoperacional_items(calificacion, observacion, plantilla_items(numero, texto, critico))')
        .eq('fecha', fecha)
        .eq('equipo_id', equipoId)
        .neq('estado', 'anulado')
        .order('capturado_en', ascending: false)
        .limit(1)
        .maybeSingle(),
  );
});
