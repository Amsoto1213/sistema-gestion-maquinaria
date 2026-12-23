import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import '../../core/adjuntos/adjuntos_repository.dart';
import '../../core/cola/cola_salida_repository.dart';
import '../control_diario/fecha_colombia.dart';
import '../control_diario/reporte_diario_repository.dart';

/// Quien firma por la obra (HU-37): nombre, cédula y el PNG de su firma.
class FirmaRepresentante {
  const FirmaRepresentante({required this.nombre, required this.cedula, required this.ruta});

  final String nombre;
  final String cedula;
  final String ruta;
}

/// Un control diario propio sin la firma del representante de la obra.
class ControlSinFirma {
  const ControlSinFirma({
    required this.clientId,
    required this.fecha,
    required this.equipo,
    required this.unidad,
    required this.lecturaFinal,
    this.trabajado,
    this.obra,
  });

  final String clientId;

  /// `yyyy-MM-dd`.
  final String fecha;
  final String equipo;
  final String unidad;
  final double? lecturaFinal;
  final double? trabajado;
  final String? obra;

  /// `dd/MM/yyyy`.
  String get fechaLegible => fecha.split('-').reversed.join('/');
}

typedef LeerDatos = Future<Map<String, dynamic>?> Function();
typedef CopiarArchivo = Future<String> Function(String ruta);

/// La copia queda junto al original, en la carpeta de adjuntos.
Future<String> copiarFirma(String ruta) async {
  final original = File(ruta);
  final copia = '${original.parent.path}${Platform.pathSeparator}${const Uuid().v4()}.png';
  await original.copy(copia);
  return copia;
}

/// Firma del representante después de enviar: uno o varios días de una vez,
/// con o sin señal. Va por la cola como `firma_obra` (rpc `firmar_por_obra`).
class FirmaObraRepository {
  FirmaObraRepository({
    required this.cola,
    required this.adjuntos,
    required this.vaciarCola,
    required this.leerDatos,
    this.programarEnvio,
    this.copiar = copiarFirma,
    DateTime Function()? ahora,
    Uuid? uuid,
  })  : _ahora = ahora ?? DateTime.now,
        _uuid = uuid ?? const Uuid();

  static const tipo = 'firma_obra';

  /// La firma del operario es la 1; la del representante, la 2.
  static const ordenOperario = 1;
  static const ordenRepresentante = 2;

  final ColaSalidaRepository cola;
  final AdjuntosRepository adjuntos;
  final VaciarCola vaciarCola;

  /// Lo guardado de `datos_campo`; no pide nada a la red.
  final LeerDatos leerDatos;
  final ProgramarEnvio? programarEnvio;
  final CopiarArchivo copiar;
  final DateTime Function() _ahora;
  final Uuid _uuid;

  /// Controles sin firma de la obra, el más reciente primero: los que dijo el
  /// servidor, más los del celular que el servidor aún no conocía, menos los
  /// que ya se firmaron aquí aunque la firma no haya salido.
  Future<List<ControlSinFirma>> pendientes() async {
    final datos = await leerDatos();
    final generado = DateTime.tryParse(datos?['generado_en'] as String? ?? '');
    final asignacion = datos?['asignacion'];
    final equipoAsignado = asignacion is Map<String, dynamic> ? asignacion['equipo'] : null;
    final firmados = await firmadosAqui(cola);
    double? numero(Object? v) => v is num ? v.toDouble() : null;

    final porId = <String, ControlSinFirma>{};
    for (final f in (datos?['firmas_pendientes'] as List?) ?? const []) {
      if (f is! Map<String, dynamic> || f['client_id'] is! String || f['fecha'] is! String) continue;
      porId[f['client_id'] as String] = ControlSinFirma(
        clientId: f['client_id'] as String,
        fecha: f['fecha'] as String,
        equipo: f['equipo'] as String? ?? '',
        unidad: f['unidad'] as String? ?? 'h',
        lecturaFinal: numero(f['lectura_final']),
        trabajado: numero(f['trabajado']),
        obra: f['obra'] as String?,
      );
    }
    for (final fila in await cola.deTipo(ReporteDiarioRepository.tipo)) {
      // Lo que el servidor ya tenía al armar esa lista lo decide el servidor.
      if (fila.estado == 'enviado' && generado != null && fila.capturadoEn.isBefore(generado)) continue;
      final p = jsonDecode(fila.payload) as Map<String, dynamic>;
      if (p['representante_firmado_en'] != null || porId.containsKey(fila.clientId)) continue;
      final esElMismo = equipoAsignado is Map<String, dynamic> && equipoAsignado['id'] == p['equipo_id'];
      porId[fila.clientId] = ControlSinFirma(
        clientId: fila.clientId,
        fecha: fechaColombia(fila.capturadoEn),
        equipo: esElMismo ? equipoAsignado['codigo'] as String? ?? '' : '',
        unidad: esElMismo ? equipoAsignado['unidad'] as String? ?? 'h' : 'h',
        lecturaFinal: numero(p['lectura_final']),
      );
    }
    return porId.values.where((c) => !firmados.contains(c.clientId)).toList()
      ..sort((a, b) => b.fecha.compareTo(a.fecha));
  }

  /// `client_id` de los controles firmados después en este celular.
  static Future<Set<String>> firmadosAqui(ColaSalidaRepository cola) async {
    return {
      for (final f in await cola.deTipo(tipo))
        ...List<String>.from((jsonDecode(f.payload) as Map<String, dynamic>)['reportes'] as List? ?? const []),
    };
  }

  /// El último que firmó en este celular, para no escribirlo cada día.
  Future<({String nombre, String cedula})?> ultimoRepresentante() async {
    ({String nombre, String cedula, DateTime cuando})? ultimo;
    void mirar(Object? nombre, Object? cedula, DateTime cuando) {
      if (nombre is! String || nombre.isEmpty) return;
      final u = ultimo;
      if (u == null || cuando.isAfter(u.cuando)) {
        ultimo = (nombre: nombre, cedula: cedula as String? ?? '', cuando: cuando);
      }
    }

    for (final f in await cola.deTipo(ReporteDiarioRepository.tipo)) {
      final p = jsonDecode(f.payload) as Map<String, dynamic>;
      mirar(p['representante_nombre'], p['representante_cedula'], f.capturadoEn);
    }
    for (final f in await cola.deTipo(tipo)) {
      final p = jsonDecode(f.payload) as Map<String, dynamic>;
      mirar(p['nombre'], p['cedula'], f.capturadoEn);
    }
    final u = ultimo;
    return u == null ? null : (nombre: u.nombre, cedula: u.cedula);
  }

  /// Guarda la firma de [reportes] y la deja saliendo, sin esperar la red. La imagen se copia por
  /// reporte: cada una sube y se borra por su cuenta, y espera a su reporte.
  Future<void> firmar(List<String> reportes, FirmaRepresentante firma) async {
    // Si ya se firmó aquí, no se firma dos veces: la segunda imagen taparía la primera.
    final yaFirmados = await firmadosAqui(cola);
    reportes = [for (final r in reportes) if (!yaFirmados.contains(r)) r];
    if (reportes.isEmpty) return;
    final instante = _ahora();
    final clientId = _uuid.v4();
    final rutas = [firma.ruta];
    while (rutas.length < reportes.length) {
      rutas.add(await copiar(firma.ruta));
    }
    // Primero las imágenes: si la app se cierra a la mitad, no queda una
    // firma registrada sin su imagen.
    for (final (i, reporte) in reportes.indexed) {
      await adjuntos.registrar(reporte, [adjuntoRepresentante(reporte, rutas[i])]);
    }
    final cedula = firma.cedula.trim();
    await cola.encolar(
      clientId: clientId,
      tipo: tipo,
      payloadJson: jsonEncode({
        'client_id': clientId,
        'nombre': firma.nombre.trim(),
        'cedula': cedula.isEmpty ? null : cedula,
        'firmado_en': instante.toUtc().toIso8601String(),
        'reportes': reportes,
      }),
      capturadoEn: instante,
    );
    await programarEnvio?.call();
    // No se espera: subir varias imágenes con mala señal tarda, y la firma ya
    // quedó guardada. Sin señal sigue en la cola.
    unawaited(_enviarSinFallar());
  }

  Future<void> _enviarSinFallar() async {
    try {
      await vaciarCola();
    } catch (_) {}
  }

  static NuevoAdjunto adjuntoRepresentante(String reporte, String ruta) => NuevoAdjunto(
        entidad: ReporteDiarioRepository.tipo,
        entidadClientId: reporte,
        categoria: 'firma',
        ruta: ruta,
        mime: 'image/png',
        orden: ordenRepresentante,
      );
}
