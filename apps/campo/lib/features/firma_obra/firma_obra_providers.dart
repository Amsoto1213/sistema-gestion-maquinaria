import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cola/segundo_plano.dart';
import '../../core/providers.dart';
import 'firma_obra_repository.dart';

final firmaObraRepositoryProvider = Provider<FirmaObraRepository>((ref) {
  return FirmaObraRepository(
    cola: ref.watch(colaSalidaRepositoryProvider),
    adjuntos: ref.watch(adjuntosRepositoryProvider),
    vaciarCola: () => ref.read(enviadorColaProvider).vaciar(),
    leerDatos: () => ref.read(datosCampoRepositoryProvider).leerCache(),
    programarEnvio: programarEnvioEnSegundoPlano,
  );
});
