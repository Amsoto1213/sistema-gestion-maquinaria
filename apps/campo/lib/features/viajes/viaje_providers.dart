import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cola/segundo_plano.dart';
import '../../core/providers.dart';
import 'viaje_repository.dart';

final viajeRepositoryProvider = Provider<ViajeRepository>((ref) {
  return ViajeRepository(
    cola: ref.watch(colaSalidaRepositoryProvider),
    vaciarCola: () => ref.read(enviadorColaProvider).vaciar(),
    adjuntos: ref.watch(adjuntosRepositoryProvider),
    programarEnvio: programarEnvioEnSegundoPlano,
  );
});
