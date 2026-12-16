import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cola/segundo_plano.dart';
import '../../core/providers.dart';
import 'solicitud_combustible_repository.dart';

final solicitudCombustibleRepositoryProvider = Provider<SolicitudCombustibleRepository>((ref) {
  return SolicitudCombustibleRepository(
    cola: ref.watch(colaSalidaRepositoryProvider),
    vaciarCola: () => ref.read(enviadorColaProvider).vaciar(),
    programarEnvio: programarEnvioEnSegundoPlano,
  );
});
