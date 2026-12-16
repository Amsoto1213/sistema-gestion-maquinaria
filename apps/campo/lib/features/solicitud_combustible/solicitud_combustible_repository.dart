import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../core/cola/cola_salida_repository.dart';
import '../../core/datos_campo/asignacion_campo.dart';

typedef VaciarCola = Future<void> Function();
typedef ProgramarEnvio = Future<void> Function();

/// Resultado de pedir combustible: si salió ya o quedó en el celular.
enum EnvioSolicitud { enviada, guardadaSinSenal }

/// Pedido de combustible (HU-16). Va a la cola como cualquier reporte de
/// campo: se guarda primero en el celular y sale solo al volver la señal.
/// El servidor pone persona, equipo y obra desde la asignación
/// (`t10_contexto`); aquí van solo como respaldo (CLAUDE.md, regla 2).
class SolicitudCombustibleRepository {
  SolicitudCombustibleRepository({
    required this.cola,
    required this.vaciarCola,
    this.programarEnvio,
    DateTime Function()? ahora,
    Uuid? uuid,
  })  : _ahora = ahora ?? DateTime.now,
        _uuid = uuid ?? const Uuid();

  static const tipo = 'solicitud_combustible';

  /// Un pedido más reciente que esto se considera "ya pedido": la app avisa
  /// antes de repetirlo (el encargado aún no lo ha atendido, o va en camino).
  static const ventanaRepetido = Duration(hours: 4);

  final ColaSalidaRepository cola;
  final VaciarCola vaciarCola;
  final ProgramarEnvio? programarEnvio;
  final DateTime Function() _ahora;
  final Uuid _uuid;

  Future<EnvioSolicitud> pedir({
    required AsignacionCampo asignacion,
    String nota = '',
  }) async {
    final instante = _ahora();
    final clientId = _uuid.v4();
    final limpia = nota.trim();
    final payload = <String, dynamic>{
      'client_id': clientId,
      'solicitante_id': asignacion.operadorId,
      'equipo_id': asignacion.equipoId,
      'obra_id': asignacion.obraId,
      'nota': limpia.isEmpty ? null : limpia,
      'capturado_en': instante.toUtc().toIso8601String(),
    };
    await cola.encolar(
      clientId: clientId,
      tipo: tipo,
      payloadJson: jsonEncode(payload),
      capturadoEn: instante,
    );
    await programarEnvio?.call();
    try {
      await vaciarCola();
    } catch (_) {}
    final fila = await cola.porClientId(clientId);
    return fila?.estado == 'enviado' ? EnvioSolicitud.enviada : EnvioSolicitud.guardadaSinSenal;
  }

  /// Hora del último pedido hecho desde este celular dentro de
  /// [ventanaRepetido], o null. Sirve para avisar "Ya pidió combustible".
  Future<DateTime?> ultimoPedidoReciente() async {
    final filas = await cola.deTipo(tipo);
    if (filas.isEmpty) return null;
    final ultimo = filas.first.capturadoEn;
    return _ahora().difference(ultimo) < ventanaRepetido ? ultimo : null;
  }
}
