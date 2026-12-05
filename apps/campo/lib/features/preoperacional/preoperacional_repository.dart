import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../core/cola/cola_salida_repository.dart';
import '../../core/datos_campo/asignacion_campo.dart';
import '../control_diario/fecha_colombia.dart';
import 'concepto.dart';
import 'plantilla_preop.dart';

/// Un ítem en M del preoperacional de hoy, para mostrarlo.
class ItemMalo {
  const ItemMalo({required this.numero, required this.texto, required this.critico, this.observacion});

  final int numero;
  final String texto;
  final bool critico;
  final String? observacion;
}

/// El preoperacional de hoy, venga de la cola local o del servidor.
class PreoperacionalDeHoy {
  const PreoperacionalDeHoy({
    required this.concepto,
    required this.enviado,
    this.itemsMalos = const [],
    this.aRevisar = false,
    this.conVobo = false,
    this.fallido = false,
    this.rechazos = 0,
  });

  /// El del celular mientras no ha llegado; el del servidor después.
  final Concepto concepto;

  /// false: está en el celular esperando señal.
  final bool enviado;
  final List<ItemMalo> itemsMalos;
  final bool aRevisar;

  /// La administradora ya le dio el Vo.Bo. en el panel.
  final bool conVobo;
  final bool fallido;
  final int rechazos;
}

typedef VaciarCola = Future<void> Function();
typedef ProgramarEnvio = Future<void> Function();
typedef ConsultarPreopRemoto = Future<Map<String, dynamic>?> Function(String fecha, String equipoId);

/// Preoperacional (HU-08): se guarda primero en la cola local con su
/// `client_id` y se envía por `rpc('enviar_preoperacional')`, que es
/// idempotente (CLAUDE.md reglas 1 y 4). Persona, obra y fecha las fija el
/// servidor; el equipo va como respaldo (regla 2).
class PreoperacionalRepository {
  PreoperacionalRepository({
    required this.cola,
    required this.vaciarCola,
    required this.consultarRemoto,
    this.programarEnvio,
    DateTime Function()? ahora,
    Uuid? uuid,
  })  : _ahora = ahora ?? DateTime.now,
        _uuid = uuid ?? const Uuid();

  static const tipo = 'preoperacional';

  final ColaSalidaRepository cola;
  final VaciarCola vaciarCola;
  final ConsultarPreopRemoto consultarRemoto;
  final ProgramarEnvio? programarEnvio;
  final DateTime Function() _ahora;
  final Uuid _uuid;

  /// Guarda y trata de enviar. Con o sin señal queda guardado. Devuelve el
  /// concepto calculado en el celular: es el que manda mientras no hay señal.
  Future<Concepto> enviar({
    required AsignacionCampo asignacion,
    required PlantillaPreop plantilla,
    required Map<String, Calificacion> calificaciones,
    required Map<String, String> observaciones,
    required double? lecturaInicial,
  }) async {
    final concepto = calcularConcepto(plantilla.items, calificaciones);
    if (concepto == Concepto.incompleto) {
      throw StateError('Un preoperacional incompleto no se envía');
    }
    final instante = _ahora();
    final clientId = _uuid.v4();
    final anterior = asignacion.lecturaAnterior;
    final payload = <String, dynamic>{
      'client_id': clientId,
      'equipo_id': asignacion.equipoId,
      'plantilla_id': plantilla.id,
      'capturado_en': instante.toUtc().toIso8601String(),
      'lectura_inicial': lecturaInicial,
      'lectura_corregida': anterior != null && lecturaInicial != anterior,
      'turno': null,
      'items': [
        for (final item in plantilla.items)
          {
            // Cada ítem lleva su propio client_id: con él se enlaza su foto
            // en `adjuntos` (HU-19), que puede llegar antes o después.
            'client_id': _uuid.v4(),
            'plantilla_item_id': item.id,
            'calificacion': calificaciones[item.id]!.valor,
            'observacion': _limpio(observaciones[item.id]),
          },
      ],
      // Solo para mostrarlo sin señal; el servidor lo recalcula.
      'fecha': fechaColombia(instante),
      'concepto_celular': concepto.valor,
      'items_malos': [
        for (final item in plantilla.items)
          if (calificaciones[item.id] == Calificacion.malo)
            {
              'numero': item.numero,
              'texto': item.texto,
              'critico': item.critico,
              'observacion': _limpio(observaciones[item.id]),
            },
      ],
    };
    await cola.encolar(
      clientId: clientId,
      tipo: tipo,
      payloadJson: jsonEncode(payload),
      capturadoEn: instante,
    );
    await programarEnvio?.call();
    await intentarEnviar();
    return concepto;
  }

  /// Botón "Reintentar" de un preoperacional `fallido`.
  Future<void> reintentarFallidos() async {
    await cola.reintentarFallidos();
    await programarEnvio?.call();
    await intentarEnviar();
  }

  /// Sin señal falla en silencio: el preoperacional sigue en la cola.
  Future<void> intentarEnviar() async {
    try {
      await vaciarCola();
    } catch (_) {}
  }

  /// El de hoy para el equipo asignado: primero lo local (aunque esté sin
  /// enviar) y, si no, lo que tenga el servidor (reinstalación).
  Future<PreoperacionalDeHoy?> deHoy(String equipoId) async {
    final hoy = fechaColombia(_ahora());
    for (final fila in await cola.deTipo(tipo)) {
      if (fechaColombia(fila.capturadoEn) != hoy) continue;
      final p = jsonDecode(fila.payload) as Map<String, dynamic>;
      if (p['equipo_id'] != equipoId) continue;
      if (fila.estado == 'enviado') {
        final remoto = await _intentarRemoto(hoy, equipoId);
        if (remoto != null) return _desdeServidor(remoto, p);
      }
      return PreoperacionalDeHoy(
        concepto: Concepto.desdeValor(p['concepto_celular'] as String?) ?? Concepto.apto,
        enviado: fila.estado == 'enviado',
        itemsMalos: _malosDesdePayload(p),
        fallido: fila.estado == 'fallido',
        rechazos: fila.intentos,
      );
    }
    final remoto = await _intentarRemoto(hoy, equipoId);
    return remoto == null ? null : _desdeServidor(remoto, null);
  }

  Future<Map<String, dynamic>?> _intentarRemoto(String fecha, String equipoId) async {
    try {
      return await consultarRemoto(fecha, equipoId);
    } catch (_) {
      return null; // sin señal
    }
  }

  PreoperacionalDeHoy _desdeServidor(Map<String, dynamic> f, Map<String, dynamic>? local) {
    final items = (f['preoperacional_items'] as List?) ?? const [];
    final malos = <ItemMalo>[
      for (final i in items)
        if (i is Map<String, dynamic> && i['calificacion'] == 'M')
          ItemMalo(
            numero: ((i['plantilla_items'] as Map?)?['numero'] as num?)?.toInt() ?? 0,
            texto: (i['plantilla_items'] as Map?)?['texto'] as String? ?? '',
            critico: (i['plantilla_items'] as Map?)?['critico'] == true,
            observacion: i['observacion'] as String?,
          ),
    ]..sort((a, b) => a.numero.compareTo(b.numero));
    return PreoperacionalDeHoy(
      concepto: Concepto.desdeValor(f['concepto'] as String?) ?? Concepto.apto,
      enviado: true,
      itemsMalos: malos.isNotEmpty || local == null ? malos : _malosDesdePayload(local),
      aRevisar: f['estado'] == 'a_revisar',
      conVobo: f['vobo_en'] != null,
    );
  }

  List<ItemMalo> _malosDesdePayload(Map<String, dynamic> p) => [
        for (final i in (p['items_malos'] as List? ?? const []))
          if (i is Map<String, dynamic>)
            ItemMalo(
              numero: (i['numero'] as num?)?.toInt() ?? 0,
              texto: i['texto'] as String? ?? '',
              critico: i['critico'] == true,
              observacion: i['observacion'] as String?,
            ),
      ];

  static String? _limpio(String? s) {
    final t = s?.trim() ?? '';
    return t.isEmpty ? null : t;
  }
}
