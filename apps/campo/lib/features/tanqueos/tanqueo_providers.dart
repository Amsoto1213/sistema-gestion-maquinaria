import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cola/segundo_plano.dart';
import '../../core/providers.dart';
import 'tanqueo_repository.dart';

final tanqueoRepositoryProvider = Provider<TanqueoRepository>((ref) {
  return TanqueoRepository(
    cola: ref.watch(colaSalidaRepositoryProvider),
    vaciarCola: () => ref.read(enviadorColaProvider).vaciar(),
    adjuntos: ref.watch(adjuntosRepositoryProvider),
    programarEnvio: programarEnvioEnSegundoPlano,
  );
});
