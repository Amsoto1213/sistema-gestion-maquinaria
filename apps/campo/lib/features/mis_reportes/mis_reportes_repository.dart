import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/cola/cola_salida_repository.dart';
import '../../core/db/app_database.dart';
import '../../core/providers.dart';
import '../../core/supabase/supabase_config.dart';
import '../control_diario/fecha_colombia.dart';
import '../control_diario/reporte_diario_repository.dart' show CorreccionRechazada;
import '../firma_obra/firma_obra_repository.dart';
import 'mi_reporte.dart';

typedef TraerMisReportes = Future<List<dynamic>> Function();
typedef EnviarPedidoCorreccion = Future<void> Function(TipoReporte tipo, String clientId, String nota);

final misReportesRepositoryProvider = Provider<MisReportesRepository>((ref) {
  return MisReportesRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(colaSalidaRepositoryProvider),
    quien: () => supabase.auth.currentUser?.id,
    traer: () async => await supabase.rpc('mis_reportes').timeout(const Duration(seconds: 20)) as List<dynamic>,
    enviarPedido: (tipo, clientId, nota) async {
      try {
        await supabase
            .rpc('pedir_correccion_de', params: {'p_tipo': tipo.valor, 'p_client_id': clientId, 'p_nota': nota})
            .timeout(const Duration(seconds: 20));
      } on PostgrestException catch (e) {
        // Mensaje del servidor en español (anulado, nota vacía…).
        throw CorreccionRechazada(e.message);
      }
    },
  );
});

/// Dirección temporal (10 minutos) para ver una firma que ya está en el servidor.
final urlFirmaProvider = FutureProvider.autoDispose.family<String, String>(
  retry: (_, _) => null,
  (ref, adjuntoId) async {
    final r = await supabase.functions
        .invoke('adjunto-url', method: HttpMethod.get, queryParameters: {'id': adjuntoId})
        .timeout(const Duration(seconds: 20));
    return (r.data as Map<String, dynamic>)['url'] as String;
  },
);

/// Lo que esta persona ha reportado en los últimos 60 días (HU-40). Con señal
/// lo trae del servidor y lo guarda; sin señal muestra lo guardado. Lo que aún
/// no ha salido del celular va de primero.
class MisReportesRepository {
  MisReportesRepository(
    this._db,
    this._cola, {
    required this.quien,
    required this.traer,
    required this.enviarPedido,
  });

  final AppDatabase _db;
  final ColaSalidaRepository _cola;
  final String? Function() quien;
  final TraerMisReportes traer;
  final EnviarPedidoCorreccion enviarPedido;

  /// Fila aparte en la misma tabla de `datos_campo`: se borra junto con ella al
  /// cerrar sesión.
  static const _idFila = 2;

  Future<({List<MiReporte> reportes, bool sinSenal})> obtener() async {
    var sinSenal = false;
    try {
      final persona = quien();
      final lista = await traer();
      // Si salió mientras llegaba, no se guarda: puede entrar otra persona.
      if (quien() == persona) await _guardar(lista);
    } catch (_) {
      sinSenal = true;
    }
    final delServidor = await _leer();
    final conocidos = {for (final r in delServidor) r.clientId};
    final locales = [
      for (final f in await _cola.sinEnviar())
        if (TipoReporte.deLaCola(f.tipo) case final tipo? when !conocidos.contains(f.clientId))
          MiReporte(
            tipo: tipo,
            clientId: f.clientId,
            fecha: fechaColombia(f.capturadoEn),
            estado: EstadoMiReporte.sinEnviar,
            datos: jsonDecode(f.payload) as Map<String, dynamic>,
          ),
    ]..sort((a, b) => b.fecha.compareTo(a.fecha));
    return (reportes: await _conFirmasDelCelular([...locales, ...delServidor]), sinSenal: sinSenal);
  }

  /// Las firmas hechas en este celular cuentan aunque no hayan salido, y su
  /// imagen se ve mientras siga guardada aquí.
  Future<List<MiReporte>> _conFirmasDelCelular(List<MiReporte> reportes) async {
    final rutas = {
      for (final a in await (_db.select(_db.adjuntosPendientes)..where((t) => t.categoria.equals('firma'))).get())
        (a.entidadClientId, a.orden): a.ruta,
    };
    final firmadosPorObra = await FirmaObraRepository.firmadosAqui(_cola);
    return [
      for (final r in reportes)
        r.conFirmas([
          for (final f in r.estado == EstadoMiReporte.sinEnviar ? FirmaReporte.deTipo(r.tipo) : r.firmas)
            f.conRuta(
              rutas[(r.clientId, f.orden)],
              firmado: r.tipo == TipoReporte.controlDiario &&
                  f.orden == FirmaObraRepository.ordenRepresentante &&
                  firmadosPorObra.contains(r.clientId),
            ),
        ]),
    ];
  }

  /// Necesita señal: no cambia lo reportado, solo lo marca con la nota.
  /// Devuelve null si se pudo, o el problema en palabras.
  Future<String?> pedirCorreccion(MiReporte r, String nota) async {
    final n = nota.trim();
    if (n.length < 5) return 'Escriba qué hay que corregir.';
    try {
      await enviarPedido(r.tipo, r.clientId, n);
      return null;
    } on CorreccionRechazada catch (e) {
      return e.mensaje;
    } catch (_) {
      return 'Sin señal. Inténtelo cuando tenga señal.';
    }
  }

  Future<void> _guardar(List<dynamic> lista) {
    return _db.into(_db.cacheDatosCampo).insertOnConflictUpdate(
          CacheDatosCampoCompanion.insert(id: const Value(_idFila), json: jsonEncode(lista), generadoEn: DateTime.now()),
        );
  }

  Future<List<MiReporte>> _leer() async {
    final fila = await (_db.select(_db.cacheDatosCampo)..where((t) => t.id.equals(_idFila))).getSingleOrNull();
    if (fila == null) return const [];
    return [
      for (final x in jsonDecode(fila.json) as List<dynamic>)
        if (x is Map<String, dynamic>) ?MiReporte.desde(x),
    ];
  }
}
