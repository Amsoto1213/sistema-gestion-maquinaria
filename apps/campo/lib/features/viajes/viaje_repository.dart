import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../core/adjuntos/adjuntos_repository.dart';
import '../../core/cola/cola_salida_repository.dart';
import '../../core/cola/espera_envio.dart';
import '../../core/datos_campo/asignacion_campo.dart';
import '../control_diario/fecha_colombia.dart';

typedef VaciarCola = Future<void> Function();
typedef ProgramarEnvio = Future<void> Function();

/// Canteras que manda `datos_campo` al conductor (lista de textos).
List<String> canterasDe(Map<String, dynamic>? datos) {
  final l = datos?['canteras'];
  if (l is! List) return const [];
  return [for (final c in l) if (c is String && c.trim().isNotEmpty) c.trim()];
}

/// Opción de una lista de `datos_campo` (obras, materiales).
class Opcion {
  const Opcion(this.id, this.nombre);
  final Object id;
  final String nombre;

  static List<Opcion> lista(Map<String, dynamic>? datos, String clave) {
    final l = datos?[clave];
    if (l is! List) return const [];
    return [
      for (final e in l)
        if (e is Map<String, dynamic> && e['id'] != null) Opcion(e['id'] as Object, '${e['nombre'] ?? ''}'),
    ];
  }
}

/// Lo que llenó el conductor en un viaje (HU-15).
class NuevoViaje {
  const NuevoViaje({
    required this.materialId,
    required this.materialOtro,
    required this.cantera,
    required this.m3,
    required this.horaCargue,
    required this.horaDescargue,
    required this.puntoCargue,
    required this.puntoDescargue,
    required this.receptorNombre,
    required this.observaciones,
    this.recibo = '',
    this.datosExtra = const {},
    this.firma,
    this.firmaConductor,
    this.fotos = const [],
  });

  /// null si eligió "Otro" (va en [materialOtro]).
  final int? materialId;
  final String materialOtro;
  final String cantera;
  final double m3;
  final DateTime? horaCargue;
  final DateTime? horaDescargue;
  final String puntoCargue;
  final String puntoDescargue;
  final String receptorNombre;
  final String observaciones;

  /// Número de la remisión o recibo en papel (opcional, para cruzar).
  final String recibo;

  /// Respuestas a los ítems configurables, por id (HU-33).
  final Map<String, Object> datosExtra;

  /// Ruta de la firma de quien recibe; null = "Sin firma".
  final String? firma;

  /// Ruta de la firma del conductor (HU-38); va con orden [ViajeRepository.ordenConductor].
  final String? firmaConductor;

  /// Hasta [ViajeRepository.maxFotos].
  final List<String> fotos;

  /// Para guardar el borrador en el celular (no es el payload del servidor).
  Map<String, dynamic> aJson() => {
        'material_id': materialId,
        'material_otro': materialOtro,
        'cantera': cantera,
        'm3': m3,
        'hora_cargue': horaCargue?.toUtc().toIso8601String(),
        'hora_descargue': horaDescargue?.toUtc().toIso8601String(),
        'punto_cargue': puntoCargue,
        'punto_descargue': puntoDescargue,
        'receptor_nombre': receptorNombre,
        'observaciones': observaciones,
        'recibo': recibo,
        'datos_extra': datosExtra,
        'firma': firma,
        'firma_conductor': firmaConductor,
        'fotos': fotos,
      };

  static NuevoViaje desdeJson(Map<String, dynamic> j) {
    DateTime? hora(Object? v) => v is String ? DateTime.tryParse(v) : null;
    return NuevoViaje(
      materialId: (j['material_id'] as num?)?.toInt(),
      materialOtro: j['material_otro'] as String? ?? '',
      cantera: j['cantera'] as String? ?? '',
      m3: (j['m3'] as num?)?.toDouble() ?? 0,
      horaCargue: hora(j['hora_cargue']),
      horaDescargue: hora(j['hora_descargue']),
      puntoCargue: j['punto_cargue'] as String? ?? '',
      puntoDescargue: j['punto_descargue'] as String? ?? '',
      receptorNombre: j['receptor_nombre'] as String? ?? '',
      observaciones: j['observaciones'] as String? ?? '',
      recibo: j['recibo'] as String? ?? '',
      datosExtra: {
        if (j['datos_extra'] case final Map<String, dynamic> extra)
          for (final MapEntry(:key, :value) in extra.entries) key: ?(value as Object?),
      },
      firma: j['firma'] as String?,
      firmaConductor: j['firma_conductor'] as String?,
      fotos: [for (final f in (j['fotos'] as List? ?? const [])) f as String],
    );
  }
}

/// Un viaje empezado al cargar que aún no se envía (HU-15: el viaje dura
/// horas; se guarda al cargar y se envía al descargar).
class BorradorViaje {
  const BorradorViaje({required this.clientId, required this.empezadoEn, required this.viaje});
  final String clientId;
  final DateTime empezadoEn;
  final NuevoViaje viaje;
}

/// Un viaje del día, para la lista y los totales del celular.
class ViajeDeHoy {
  const ViajeDeHoy({
    required this.clientId,
    required this.capturadoEn,
    required this.material,
    required this.m3,
    required this.enviado,
    required this.fallido,
  });

  final String clientId;
  final DateTime capturadoEn;
  final String material;
  final double m3;
  final bool enviado;
  final bool fallido;
}

/// Viaje de volqueta (HU-15): un registro por viaje (ADR-04). Guarda primero
/// en la cola con su `client_id`; la cola lo inserta en `viajes_material` con
/// `on conflict (client_id) do nothing`. Obra, persona, equipo y fecha los
/// fija el servidor: la obra es la de la volqueta (CLAUDE.md, regla 2).
class ViajeRepository {
  ViajeRepository({
    required this.cola,
    required this.vaciarCola,
    this.adjuntos,
    this.programarEnvio,
    DateTime Function()? ahora,
    Uuid? uuid,
  })  : _ahora = ahora ?? DateTime.now,
        _uuid = uuid ?? const Uuid();

  static const tipo = 'viaje_material';
  static const maxFotos = 4;

  /// La firma de quien recibe va con orden 1 y la del conductor con 2.
  static const ordenConductor = 2;

  /// Va en observaciones cuando quien recibe no firmó: la administradora lo
  /// ve, y el viaje llega igual (regla 3).
  static const notaSinFirma = '(sin firma de quien recibe)';

  final ColaSalidaRepository cola;
  final VaciarCola vaciarCola;
  final AdjuntosRepository? adjuntos;
  final ProgramarEnvio? programarEnvio;
  final DateTime Function() _ahora;
  final Uuid _uuid;

  /// Guarda el viaje en el celular sin enviarlo. Con [borrador] reemplaza ese
  /// mismo (mismo client_id). Devuelve el client_id.
  Future<String> guardarBorrador({required NuevoViaje viaje, BorradorViaje? borrador}) async {
    final clientId = borrador?.clientId ?? _uuid.v4();
    await cola.guardarBorrador(
      clientId: clientId,
      tipo: tipo,
      payloadJson: jsonEncode({'borrador': viaje.aJson()}),
      capturadoEn: borrador?.empezadoEn ?? _ahora(),
    );
    return clientId;
  }

  /// El viaje en curso, si hay uno.
  Future<BorradorViaje?> borrador() async {
    final fila = await cola.borradorDe(tipo);
    if (fila == null) return null;
    final p = jsonDecode(fila.payload) as Map<String, dynamic>;
    return BorradorViaje(
      clientId: fila.clientId,
      empezadoEn: fila.capturadoEn,
      viaje: NuevoViaje.desdeJson(p['borrador'] as Map<String, dynamic>),
    );
  }

  /// Descarta el viaje en curso (no se hizo). Las fotos y la firma ya
  /// tomadas las borra quien llama.
  Future<void> descartarBorrador(BorradorViaje b) => cola.borrarBorrador(b.clientId);

  /// Guarda y trata de enviar. Devuelve el `client_id`. El payload lleva
  /// solo columnas de `viajes_material`: la cola lo inserta tal cual. Con
  /// [borrador], conserva su client_id y la hora en que se empezó.
  Future<String> enviar({
    required AsignacionCampo asignacion,
    required NuevoViaje viaje,
    BorradorViaje? borrador,
  }) async {
    final instante = borrador?.empezadoEn ?? _ahora();
    final clientId = borrador?.clientId ?? _uuid.v4();
    String? limpio(String s) => s.trim().isEmpty ? null : s.trim();
    var obs = limpio(viaje.observaciones);
    if (viaje.firma == null) obs = obs == null ? notaSinFirma : '$obs $notaSinFirma';
    final payload = <String, dynamic>{
      'client_id': clientId,
      'conductor_id': asignacion.operadorId,
      'equipo_id': asignacion.equipoId,
      'obra_id': asignacion.obraId, // respaldo: la obra es la de la volqueta
      'fecha': fechaColombia(instante),
      'capturado_en': instante.toUtc().toIso8601String(),
      'material_id': viaje.materialId,
      'material_otro': viaje.materialId == null ? limpio(viaje.materialOtro) : null,
      'cantera': limpio(viaje.cantera),
      'm3': viaje.m3,
      'hora_cargue': viaje.horaCargue?.toUtc().toIso8601String(),
      'hora_descargue': viaje.horaDescargue?.toUtc().toIso8601String(),
      'punto_cargue': limpio(viaje.puntoCargue),
      'punto_descargue': limpio(viaje.puntoDescargue),
      'receptor_nombre': limpio(viaje.receptorNombre),
      'recibo': limpio(viaje.recibo),
      'observaciones': obs,
      if (viaje.datosExtra.isNotEmpty) 'datos_extra': viaje.datosExtra,
    };
    await cola.encolar(
      clientId: clientId,
      tipo: tipo,
      payloadJson: jsonEncode(payload),
      capturadoEn: instante,
    );
    await adjuntos?.registrar(clientId, [
      if (viaje.firma != null)
        NuevoAdjunto(
          entidad: tipo,
          entidadClientId: clientId,
          categoria: 'firma',
          ruta: viaje.firma!,
          mime: 'image/png',
        ),
      if (viaje.firmaConductor != null)
        NuevoAdjunto(
          entidad: tipo,
          entidadClientId: clientId,
          categoria: 'firma',
          ruta: viaje.firmaConductor!,
          mime: 'image/png',
          orden: ordenConductor,
        ),
      for (var i = 0; i < viaje.fotos.length && i < maxFotos; i++)
        NuevoAdjunto(
          entidad: tipo,
          entidadClientId: clientId,
          categoria: 'foto',
          ruta: viaje.fotos[i],
          mime: 'image/jpeg',
          orden: i + 1,
        ),
    ]);
    await programarEnvio?.call();
    await intentarEnviar(tope: topeEsperaEnvio);
    return clientId;
  }

  Future<void> intentarEnviar({Duration? tope}) => vaciarSinFallar(vaciarCola, tope: tope);

  /// Los viajes de hoy (fecha de Colombia) guardados en este celular, el más
  /// reciente primero. Funciona sin señal. [materiales] da el nombre.
  Future<List<ViajeDeHoy>> deHoy({List<Opcion> materiales = const []}) async {
    final hoy = fechaColombia(_ahora());
    final nombres = {for (final m in materiales) m.id: m.nombre};
    final filas = await cola.deTipo(tipo);
    return [
      for (final f in filas)
        if (f.estado != 'borrador' && fechaColombia(f.capturadoEn) == hoy)
          () {
            final p = jsonDecode(f.payload) as Map<String, dynamic>;
            return ViajeDeHoy(
              clientId: f.clientId,
              capturadoEn: f.capturadoEn,
              material: (p['material_otro'] as String?) ?? nombres[p['material_id']] ?? 'Material',
              m3: (p['m3'] as num?)?.toDouble() ?? 0,
              enviado: f.estado == 'enviado',
              fallido: f.estado == 'fallido',
            );
          }(),
    ];
  }

  Future<void> reintentarFallidos() async {
    await cola.reintentarFallidos();
    await intentarEnviar();
  }
}

/// Total de viajes y m³ del día (HU-15).
({int viajes, double m3}) totalDelDia(List<ViajeDeHoy> viajes) =>
    (viajes: viajes.length, m3: viajes.fold(0.0, (s, v) => s + v.m3));

/// Lee un número escrito con coma o punto ("7,5" o "7.5").
double? leerNumero(String texto) => double.tryParse(texto.trim().replaceAll(',', '.'));
