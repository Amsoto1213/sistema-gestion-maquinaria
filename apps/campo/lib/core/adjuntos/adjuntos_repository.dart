import 'dart:io';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../db/app_database.dart';

/// Un archivo para registrar junto con su reporte.
class NuevoAdjunto {
  const NuevoAdjunto({
    required this.entidad,
    required this.entidadClientId,
    required this.categoria,
    required this.ruta,
    required this.mime,
    this.orden = 1,
  });

  final String entidad;
  final String entidadClientId;
  final String categoria;
  final String ruta;
  final String mime;
  final int orden;
}

/// Cola local de fotos y firmas (HU-19). El archivo vive en el almacenamiento
/// de la app y solo se borra cuando el servidor confirma (CLAUDE.md, regla 4).
class AdjuntosRepository {
  AdjuntosRepository(this._db, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final Uuid _uuid;

  /// Después de tantos rechazos del servidor deja de reintentar solo.
  static const maxIntentos = 5;

  /// Si una pasada se cortó a la mitad, otra puede tomarlo después de esto.
  static const vigenciaReclamo = Duration(minutes: 5);

  /// Registra los adjuntos de un reporte. Volver a registrar el mismo
  /// (entidad, client_id, categoría, orden) reemplaza el archivo.
  Future<void> registrar(String reporteClientId, List<NuevoAdjunto> adjuntos) {
    return _db.batch((b) {
      for (final a in adjuntos) {
        b.insert(
          _db.adjuntosPendientes,
          AdjuntosPendientesCompanion.insert(
            id: _uuid.v4(),
            reporteClientId: reporteClientId,
            entidad: a.entidad,
            entidadClientId: a.entidadClientId,
            categoria: a.categoria,
            orden: Value(a.orden),
            ruta: a.ruta,
            mime: a.mime,
          ),
          onConflict: DoUpdate<$AdjuntosPendientesTable, AdjuntosPendiente>.withExcluded(
            (old, excluded) => AdjuntosPendientesCompanion.custom(
              ruta: excluded.ruta,
              mime: excluded.mime,
              estado: const Constant('pendiente'),
              intentos: const Constant(0),
            ),
            target: [
              _db.adjuntosPendientes.entidad,
              _db.adjuntosPendientes.entidadClientId,
              _db.adjuntosPendientes.categoria,
              _db.adjuntosPendientes.orden,
            ],
          ),
        );
      }
    });
  }

  /// Los que ya pueden subir: su reporte llegó al servidor (está `enviado`
  /// en la cola o ya no está en ella) y no se rindieron tras varios rechazos.
  Future<List<AdjuntosPendiente>> listosParaSubir() {
    final a = _db.adjuntosPendientes;
    return (_db.select(a)
          ..where((t) =>
              t.estado.equals('pendiente') &
              notExistsQuery(_db.select(_db.colaSalida)
                ..where((c) => c.clientId.equalsExp(t.reporteClientId) & c.estado.equals('enviado').not())))
          ..orderBy([(t) => OrderingTerm.asc(t.creadoEn)]))
        .get();
  }

  /// Cuántos faltan por subir (incluye los que esperan a su reporte).
  Future<int> cuantosSinSubir() async {
    final a = _db.adjuntosPendientes;
    final c = a.id.count();
    final q = _db.selectOnly(a)..addColumns([c]);
    return (await q.getSingle()).read(c) ?? 0;
  }

  /// Aparta el adjunto para esta pasada. false si otra lo tiene.
  Future<bool> reclamar(String id, DateTime ahora) async {
    final limite = ahora.subtract(vigenciaReclamo);
    final n = await (_db.update(_db.adjuntosPendientes)
          ..where((t) =>
              t.id.equals(id) &
              (t.enviandoDesde.isNull() | t.enviandoDesde.isSmallerThanValue(limite))))
        .write(AdjuntosPendientesCompanion(enviandoDesde: Value(ahora)));
    return n == 1;
  }

  /// El servidor lo tiene: se borra la fila y el archivo del celular.
  Future<void> confirmar(AdjuntosPendiente a) async {
    await (_db.delete(_db.adjuntosPendientes)..where((t) => t.id.equals(a.id))).go();
    try {
      final f = File(a.ruta);
      if (await f.exists()) await f.delete();
    } catch (_) {
      // Un archivo que no se pudo borrar solo ocupa espacio; el servidor ya lo tiene.
    }
  }

  /// Falló la subida. [cuentaIntento]: el servidor lo rechazó (no fue la red).
  Future<void> marcarError(String id, String error, {required bool cuentaIntento}) async {
    await _db.transaction(() async {
      final fila = await (_db.select(_db.adjuntosPendientes)..where((t) => t.id.equals(id))).getSingleOrNull();
      if (fila == null) return;
      final intentos = fila.intentos + (cuentaIntento ? 1 : 0);
      await (_db.update(_db.adjuntosPendientes)..where((t) => t.id.equals(id))).write(AdjuntosPendientesCompanion(
        intentos: Value(intentos),
        ultimoError: Value(error.length > 500 ? error.substring(0, 500) : error),
        estado: Value(intentos >= maxIntentos ? 'fallido' : 'pendiente'),
        enviandoDesde: const Value(null),
      ));
    });
  }

  /// No tiene arreglo reintentando (el archivo ya no existe): queda `fallido`.
  Future<void> rendir(String id, String error) {
    return (_db.update(_db.adjuntosPendientes)..where((t) => t.id.equals(id))).write(AdjuntosPendientesCompanion(
      estado: const Value('fallido'),
      ultimoError: Value(error),
      enviandoDesde: const Value(null),
    ));
  }

  /// Suelta el reclamo sin contar nada (p. ej., el archivo aún no se pudo leer).
  Future<void> soltar(String id) {
    return (_db.update(_db.adjuntosPendientes)..where((t) => t.id.equals(id)))
        .write(const AdjuntosPendientesCompanion(enviandoDesde: Value(null)));
  }

  /// "Reintentar": los rendidos vuelven a la cola.
  Future<void> reintentarFallidos() {
    return (_db.update(_db.adjuntosPendientes)..where((t) => t.estado.equals('fallido')))
        .write(const AdjuntosPendientesCompanion(estado: Value('pendiente'), intentos: Value(0)));
  }

  Future<List<AdjuntosPendiente>> todos() => _db.select(_db.adjuntosPendientes).get();
}
