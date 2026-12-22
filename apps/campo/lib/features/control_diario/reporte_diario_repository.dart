import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../core/adjuntos/adjuntos_repository.dart';
import '../../core/cola/cola_salida_repository.dart';
import '../../core/datos_campo/asignacion_campo.dart';
import '../firma_obra/firma_obra_repository.dart';
import 'control_diario_form.dart';
import 'fecha_colombia.dart';

/// El reporte del día, venga de la cola local o del servidor.
class ReporteDeHoy {
  const ReporteDeHoy({
    required this.lecturaFinal,
    required this.huboStandby,
    required this.novedades,
    required this.novedadOtro,
    required this.observaciones,
    required this.enviado,
    required this.firmado,
    required this.aRevisar,
    this.fallido = false,
    this.rechazos = 0,
    this.administradoraAvisada = false,
    this.clientId,
    this.correccionPedida = false,
  });

  /// El `client_id` del reporte; con él se pide la corrección (HU-12).
  final String? clientId;

  /// El operador ya pidió que se lo corrijan: está a revisar con su nota.
  final bool correccionPedida;

  final double? lecturaFinal;
  final bool huboStandby;
  final List<String> novedades;
  final String? novedadOtro;
  final String? observaciones;

  /// false: está en el celular esperando señal.
  final bool enviado;

  /// Ya tiene la firma del representante de la obra (HU-37).
  final bool firmado;

  /// El servidor lo marcó "a revisar" (no se rechaza; se revisa).
  final bool aRevisar;

  /// El servidor lo rechazó varias veces: sigue en el celular, ya no se
  /// reintenta solo y la persona debe avisar o reintentar.
  final bool fallido;

  /// Veces que el servidor lo rechazó (la falta de señal no cuenta). Con
  /// 1 a 4 sigue en la cola y se reintenta con la tarea de cada 15 min; con
  /// [ColaSalidaRepository.maxIntentos] ya es [fallido].
  final int rechazos;

  /// El aviso del último rechazo llegó al servidor: el panel ya lo muestra.
  final bool administradoraAvisada;
}

typedef VaciarCola = Future<void> Function();
typedef ProgramarEnvio = Future<void> Function();
typedef ConsultarRemoto = Future<Map<String, dynamic>?> Function(String fecha);
typedef PedirCorreccionRemoto = Future<void> Function(String clientId, String nota);

/// El servidor no aceptó el pedido de corrección (no es de hoy, nota vacía…).
/// Cualquier otro error se toma como falta de señal.
class CorreccionRechazada implements Exception {
  const CorreccionRechazada(this.mensaje);
  final String mensaje;
}

/// Prefijo con que el servidor guarda el pedido en `motivo_revision`.
const prefijoCorreccion = 'El operador pide corrección';

/// Control diario (HU-11): guarda primero en la cola local con su
/// `client_id` y `capturado_en`; la cola lo inserta con
/// `on conflict (client_id) do nothing` (CLAUDE.md reglas 1 y 4).
class ReporteDiarioRepository {
  ReporteDiarioRepository({
    required this.cola,
    required this.vaciarCola,
    required this.consultarRemoto,
    this.adjuntos,
    this.programarEnvio,
    this.pedirCorreccionRemoto,
    DateTime Function()? ahora,
    Uuid? uuid,
  })  : _ahora = ahora ?? DateTime.now,
        _uuid = uuid ?? const Uuid();

  static const tipo = 'reporte_diario';

  final ColaSalidaRepository cola;
  final VaciarCola vaciarCola;
  final ConsultarRemoto consultarRemoto;

  /// Cola de imágenes: por ahí suben las firmas.
  final AdjuntosRepository? adjuntos;

  /// Deja a Android encargado del envío por si la app se cierra sin señal.
  final ProgramarEnvio? programarEnvio;

  /// HU-12: pide al servidor marcar el reporte de hoy para corrección.
  final PedirCorreccionRemoto? pedirCorreccionRemoto;
  final DateTime Function() _ahora;
  final Uuid _uuid;

  /// Guarda y trata de enviar. Con o sin señal queda guardado: devuelve el
  /// `client_id`. Persona, obra, equipo y fecha los fija el servidor desde
  /// la asignación; aquí van solo como respaldo (CLAUDE.md regla 2).
  Future<String> enviar({
    required AsignacionCampo asignacion,
    required double lecturaFinal,
    required bool huboStandby,
    double? horasStandby,
    required Set<NovedadDiaria> novedades,
    required String novedadOtro,
    required String observaciones,
    int? actividadId,
    String actividadOtra = '',
    String recibo = '',
    Map<String, Object> datosExtra = const {},
    String? firmaOperario,
    FirmaRepresentante? representante,
  }) async {
    final instante = _ahora();
    final clientId = _uuid.v4();
    final otro = novedades.contains(NovedadDiaria.otro) ? novedadOtro.trim() : '';
    final obs = observaciones.trim();
    final cedula = representante?.cedula.trim() ?? '';
    final payload = <String, dynamic>{
      'client_id': clientId,
      'operador_id': asignacion.operadorId,
      'equipo_id': asignacion.equipoId,
      'obra_id': asignacion.obraId,
      'fecha': fechaColombia(instante),
      'capturado_en': instante.toUtc().toIso8601String(),
      'lectura_final': lecturaFinal,
      'hubo_standby': huboStandby,
      if (huboStandby && horasStandby != null) 'horas_standby': horasStandby,
      'novedades': novedades.map((n) => n.valor).toList()..sort(),
      'novedad_otro': otro.isEmpty ? null : otro,
      'observaciones': obs.isEmpty ? null : obs,
      'actividad_id': actividadId,
      'actividad_otra': actividadOtra.trim().isEmpty ? null : actividadOtra.trim(),
      if (recibo.trim().isNotEmpty) 'recibo': recibo.trim(),
      if (datosExtra.isNotEmpty) 'datos_extra': datosExtra,
      if (representante != null) ...{
        'representante_nombre': representante.nombre.trim(),
        'representante_cedula': cedula.isEmpty ? null : cedula,
        'representante_firmado_en': instante.toUtc().toIso8601String(),
      },
    };
    await cola.encolar(
      clientId: clientId,
      tipo: tipo,
      payloadJson: jsonEncode(payload),
      capturadoEn: instante,
    );
    await adjuntos?.registrar(clientId, [
      if (firmaOperario != null)
        NuevoAdjunto(
          entidad: tipo,
          entidadClientId: clientId,
          categoria: 'firma',
          ruta: firmaOperario,
          mime: 'image/png',
          orden: FirmaObraRepository.ordenOperario,
        ),
      if (representante != null) FirmaObraRepository.adjuntoRepresentante(clientId, representante.ruta),
    ]);
    await programarEnvio?.call();
    await intentarEnviar();
    return clientId;
  }

  /// HU-12: pide que la administradora corrija el reporte de hoy. Necesita
  /// señal: no cambia lo reportado, solo lo marca "a revisar" con la nota.
  /// Devuelve null si se pudo, o el problema en palabras.
  Future<String?> pedirCorreccion(String clientId, String nota) async {
    final n = nota.trim();
    if (n.length < 5) return 'Escriba qué hay que corregir.';
    final remoto = pedirCorreccionRemoto;
    if (remoto == null) return 'No se pudo enviar el pedido.';
    try {
      await remoto(clientId, n);
      return null;
    } on CorreccionRechazada catch (e) {
      return e.mensaje;
    } catch (_) {
      return 'Sin señal. Inténtelo cuando tenga señal.';
    }
  }

  /// Botón "Reintentar" de un reporte `fallido`.
  Future<void> reintentarFallidos() async {
    await cola.reintentarFallidos();
    await programarEnvio?.call();
    await intentarEnviar();
  }

  /// Sin señal falla en silencio: el reporte sigue en la cola.
  Future<void> intentarEnviar() async {
    try {
      await vaciarCola();
    } catch (_) {}
  }

  /// El reporte de hoy, si ya hay uno: primero lo local (aunque esté sin
  /// enviar) y, si no, lo que tenga el servidor (otro celular, reinstalación).
  Future<ReporteDeHoy?> reporteDeHoy() async {
    final hoy = fechaColombia(_ahora());
    final locales = await cola.deTipo(tipo);
    final firmadosAqui = await FirmaObraRepository.firmadosAqui(cola);
    for (final fila in locales) {
      if (fechaColombia(fila.capturadoEn) != hoy) continue;
      final payload = jsonDecode(fila.payload) as Map<String, dynamic>;
      if (fila.estado == 'enviado') {
        final remoto = await _intentarRemoto(hoy);
        if (remoto != null) return _desdeFila(remoto, firmadosAqui);
      }
      return _desdePayload(
        payload,
        firmado: payload['representante_firmado_en'] != null || firmadosAqui.contains(fila.clientId),
        enviado: fila.estado == 'enviado',
        fallido: fila.estado == 'fallido',
        rechazos: fila.intentos,
        administradoraAvisada: fila.avisadoEn != null,
      );
    }
    final remoto = await _intentarRemoto(hoy);
    return remoto == null ? null : _desdeFila(remoto, firmadosAqui);
  }

  /// Reportes de otros días que quedaron en `fallido`. La pantalla solo
  /// muestra el de hoy: sin este aviso, uno de ayer detenido no tendría
  /// botón "Reintentar" y no saldría nunca.
  Future<int> fallidosDeOtrosDias() async {
    final hoy = fechaColombia(_ahora());
    final locales = await cola.deTipo(tipo);
    // Una firma de la obra detenida tampoco se ve en el reporte de hoy.
    final firmas = await cola.deTipo(FirmaObraRepository.tipo);
    return locales.where((f) => f.estado == 'fallido' && fechaColombia(f.capturadoEn) != hoy).length +
        firmas.where((f) => f.estado == 'fallido').length;
  }

  Future<Map<String, dynamic>?> _intentarRemoto(String fecha) async {
    try {
      return await consultarRemoto(fecha);
    } catch (_) {
      return null; // sin señal
    }
  }

  ReporteDeHoy _desdePayload(
    Map<String, dynamic> p, {
    required bool firmado,
    required bool enviado,
    required bool fallido,
    required int rechazos,
    required bool administradoraAvisada,
  }) {
    return ReporteDeHoy(
      lecturaFinal: (p['lectura_final'] as num?)?.toDouble(),
      huboStandby: p['hubo_standby'] as bool? ?? false,
      novedades: List<String>.from(p['novedades'] as List? ?? const []),
      novedadOtro: p['novedad_otro'] as String?,
      observaciones: p['observaciones'] as String?,
      enviado: enviado,
      firmado: firmado,
      aRevisar: false,
      fallido: fallido,
      rechazos: rechazos,
      administradoraAvisada: administradoraAvisada,
      clientId: p['client_id'] as String?,
    );
  }

  ReporteDeHoy _desdeFila(Map<String, dynamic> f, Set<String> firmadosAqui) {
    return ReporteDeHoy(
      lecturaFinal: (f['lectura_final'] as num?)?.toDouble(),
      huboStandby: f['hubo_standby'] as bool? ?? false,
      novedades: List<String>.from(f['novedades'] as List? ?? const []),
      novedadOtro: f['novedad_otro'] as String?,
      observaciones: f['observaciones'] as String?,
      enviado: true,
      firmado: f['representante_firmado_en'] != null || firmadosAqui.contains(f['client_id']),
      aRevisar: f['estado'] == 'a_revisar',
      clientId: f['client_id'] as String?,
      correccionPedida: f['estado'] == 'a_revisar' &&
          (f['motivo_revision'] as String? ?? '').startsWith(prefijoCorreccion),
    );
  }
}
