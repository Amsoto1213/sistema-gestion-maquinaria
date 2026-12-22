import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../core/adjuntos/adjuntos_repository.dart';
import '../../core/cola/cola_salida_repository.dart';
import '../../core/cola/espera_envio.dart';
import '../control_diario/fecha_colombia.dart';
import 'datos_combustible.dart';

typedef VaciarCola = Future<void> Function();
typedef ProgramarEnvio = Future<void> Function();

enum Combustible {
  acpm('ACPM', 'ACPM'),
  gasolina('gasolina', 'Gasolina');

  const Combustible(this.valor, this.etiqueta);
  final String valor;
  final String etiqueta;
}

/// Lo que llenó el encargado en un tanqueo (HU-13).
class NuevoTanqueo {
  const NuevoTanqueo({
    required this.equipo,
    required this.lectura,
    required this.combustible,
    required this.galones,
    required this.valorCop,
    required this.entregadoA,
    this.precioGalon,
    this.ciudad,
    this.recibo,
    this.pagadoHyn,
    this.datosExtra = const {},
    this.firma,
    this.firmaEncargado,
    this.fotos = const [],
  });

  final EquipoTanqueo equipo;
  final double? lectura;
  final Combustible combustible;
  /// Hasta tres decimales: H&N despacha por pesos (600.000 / 10.880 = 55,147).
  final double galones;
  final int? valorCop;

  /// Precio del galón en este despacho (cambia de un tanqueo a otro).
  final double? precioGalon;

  /// Dónde se tanqueó o de dónde viene el combustible.
  final String? ciudad;

  /// Número del recibo en papel, si lo hay.
  final String? recibo;

  /// true = lo pagó H&N; false = lo cobran después; null = no lo marcó (HU-32).
  final bool? pagadoHyn;

  /// Respuestas a los ítems configurables, por id (HU-33).
  final Map<String, Object> datosExtra;

  /// Nombre de quien recibe. Si es el operador asignado, va su id.
  final String entregadoA;

  /// Ruta de la firma; null = no pudo firmar.
  final String? firma;

  /// Ruta de la firma de quien despacha (HU-38); va con orden [TanqueoRepository.ordenEncargado].
  final String? firmaEncargado;
  final List<String> fotos;
}

/// Un tanqueo de hoy, para la lista y el total del celular.
class TanqueoDeHoy {
  const TanqueoDeHoy({
    required this.clientId,
    required this.capturadoEn,
    required this.equipoId,
    required this.galones,
    required this.enviado,
    required this.fallido,
  });

  final String clientId;
  final DateTime capturadoEn;

  /// Null = Bodega.
  final String? equipoId;
  final double galones;
  final bool enviado;
  final bool fallido;
}

/// Tanqueo (HU-13). Se guarda primero en la cola con su `client_id`; la cola
/// lo inserta en `tanqueos` con `on conflict (client_id) do nothing`.
/// Despachado por, fecha y obra los fija el servidor (la obra es la de la
/// máquina tanqueada). Al llegar, el servidor cierra los pedidos pendientes
/// del equipo (HU-14).
class TanqueoRepository {
  TanqueoRepository({
    required this.cola,
    required this.vaciarCola,
    this.adjuntos,
    this.programarEnvio,
    DateTime Function()? ahora,
    Uuid? uuid,
  })  : _ahora = ahora ?? DateTime.now,
        _uuid = uuid ?? const Uuid();

  static const tipo = 'tanqueo';
  static const maxFotos = 4;

  /// La firma de quien recibe va con orden 1 y la de quien despacha con 2.
  static const ordenEncargado = 2;
  static const notaSinFirma = '(sin firma de quien recibe)';

  final ColaSalidaRepository cola;
  final VaciarCola vaciarCola;
  final AdjuntosRepository? adjuntos;
  final ProgramarEnvio? programarEnvio;
  final DateTime Function() _ahora;
  final Uuid _uuid;

  Future<String> enviar({required String despachadoPor, required NuevoTanqueo t}) async {
    final instante = _ahora();
    final clientId = _uuid.v4();
    final nombre = t.entregadoA.trim();
    final esOperador = t.equipo.operadorId != null &&
        nombre.toLowerCase() == (t.equipo.operadorNombre ?? '').trim().toLowerCase();
    // La columna es texto: "sin firma" se anota en el nombre de quien recibe
    // (el tanqueo no tiene observaciones) y llega igual (regla 3).
    final recibe = esOperador ? null : (nombre.isEmpty ? null : nombre);
    final payload = <String, dynamic>{
      'client_id': clientId,
      'despachado_por': despachadoPor,
      // Vacío = Bodega (HU-34).
      'equipo_id': t.equipo.esBodega ? null : t.equipo.id,
      'obra_id': t.equipo.obraId,
      'fecha': fechaColombia(instante),
      'capturado_en': instante.toUtc().toIso8601String(),
      'lectura': t.lectura,
      'combustible': t.combustible.valor,
      'galones': (t.galones * 1000).round() / 1000,
      'precio_galon': t.precioGalon,
      'ciudad': (t.ciudad ?? '').trim().isEmpty ? null : t.ciudad!.trim(),
      'valor_cop': t.valorCop ?? valorCalculado(t.galones, t.precioGalon),
      'recibo': (t.recibo ?? '').trim().isEmpty ? null : t.recibo!.trim(),
      if (t.pagadoHyn != null) 'pagado_hyn': t.pagadoHyn,
      if (t.datosExtra.isNotEmpty) 'datos_extra': t.datosExtra,
      'entregado_a_id': esOperador ? t.equipo.operadorId : null,
      'entregado_a_nombre': t.firma == null ? '${recibe ?? nombre} $notaSinFirma'.trim() : recibe,
    };
    await cola.encolar(
      clientId: clientId,
      tipo: tipo,
      payloadJson: jsonEncode(payload),
      capturadoEn: instante,
    );
    await adjuntos?.registrar(clientId, [
      if (t.firma != null)
        NuevoAdjunto(entidad: tipo, entidadClientId: clientId, categoria: 'firma', ruta: t.firma!, mime: 'image/png'),
      if (t.firmaEncargado != null)
        NuevoAdjunto(
          entidad: tipo,
          entidadClientId: clientId,
          categoria: 'firma',
          ruta: t.firmaEncargado!,
          mime: 'image/png',
          orden: ordenEncargado,
        ),
      for (var i = 0; i < t.fotos.length && i < maxFotos; i++)
        NuevoAdjunto(
          entidad: tipo,
          entidadClientId: clientId,
          categoria: 'foto',
          ruta: t.fotos[i],
          mime: 'image/jpeg',
          orden: i + 1,
        ),
    ]);
    await programarEnvio?.call();
    await intentarEnviar(tope: topeEsperaEnvio);
    return clientId;
  }

  Future<void> intentarEnviar({Duration? tope}) => vaciarSinFallar(vaciarCola, tope: tope);

  Future<void> reintentarFallidos() async {
    await cola.reintentarFallidos();
    await intentarEnviar();
  }

  /// Todos los tanqueos guardados en este celular, el más reciente primero.
  Future<List<TanqueoDeHoy>> todos() async {
    final filas = await cola.deTipo(tipo);
    return [
      for (final f in filas)
        () {
          final p = jsonDecode(f.payload) as Map<String, dynamic>;
          return TanqueoDeHoy(
            clientId: f.clientId,
            capturadoEn: f.capturadoEn,
            equipoId: p['equipo_id'] as String?,
            galones: (p['galones'] as num).toDouble(),
            enviado: f.estado == 'enviado',
            fallido: f.estado == 'fallido',
          );
        }(),
    ];
  }

  /// Precio del galón del último tanqueo de este celular que lo tenga: el
  /// formulario lo prellena (casi nunca cambia en el día).
  Future<double?> ultimoPrecio() async {
    for (final f in await cola.deTipo(tipo)) {
      final p = jsonDecode(f.payload) as Map<String, dynamic>;
      final precio = p['precio_galon'];
      if (precio is num) return precio.toDouble();
    }
    return null;
  }

  /// Ciudad del último tanqueo de este celular que la tenga: también se prellena.
  Future<String?> ultimaCiudad() async {
    for (final f in await cola.deTipo(tipo)) {
      final ciudad = (jsonDecode(f.payload) as Map<String, dynamic>)['ciudad'];
      if (ciudad is String && ciudad.isNotEmpty) return ciudad;
    }
    return null;
  }

  /// Los de hoy (fecha de Colombia).
  Future<List<TanqueoDeHoy>> deHoy() async {
    final hoy = fechaColombia(_ahora());
    return [for (final t in await todos()) if (fechaColombia(t.capturadoEn) == hoy) t];
  }
}

/// Pedidos que siguen pendientes (HU-14): los de `datos_campo` menos los que
/// ya atendió un tanqueo de este celular (el servidor los cierra al recibirlo,
/// pero sin señal la lista del celular no se entera).
List<SolicitudPendiente> pendientesSinAtender(List<SolicitudPendiente> pendientes, List<TanqueoDeHoy> tanqueos) {
  return [
    for (final s in pendientes)
      if (!tanqueos.any((t) => t.equipoId == s.equipoId && !t.capturadoEn.isBefore(s.capturadoEn))) s,
  ];
}

/// Valor total = galones × precio, redondeado; null si falta el precio.
int? valorCalculado(double galones, double? precio) => precio == null ? null : (galones * precio).round();

/// "55,147", "12,5", "20": hasta tres decimales, sin ceros de sobra, con coma.
String formatoGalones(double g) {
  var t = g.toStringAsFixed(3);
  if (t.contains('.')) t = t.replaceFirst(RegExp(r'\.?0+$'), '');
  return t.replaceAll('.', ',');
}

/// "600.000": pesos con punto de miles.
String formatoPesos(int v) {
  final s = v.abs().toString();
  final b = StringBuffer(v < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}
