/// Lo que el encargado de combustible necesita de `datos_campo` (HU-13 y
/// HU-14). Se arma desde el JSON cacheado: funciona sin señal.
class EquipoTanqueo {
  const EquipoTanqueo({
    required this.id,
    required this.codigo,
    required this.tipo,
    required this.esMenor,
    required this.placa,
    required this.unidad,
    required this.ultimaLectura,
    required this.operadorId,
    required this.operadorNombre,
    required this.obraId,
  });

  final String id;
  final String codigo;
  final String tipo;

  /// Ranas, canguros, trompos: horómetro opcional (HU-05, HU-13).
  final bool esMenor;
  final String? placa;

  /// 'h', 'km' o 'ninguna'.
  final String unidad;
  final double? ultimaLectura;
  final String? operadorId;
  final String? operadorNombre;

  /// Obra donde está la máquina (la obra es la de la máquina).
  final String? obraId;

  bool get pideLectura => unidad != 'ninguna';

  /// Para el buscador: código o placa, sin importar mayúsculas ni guiones.
  bool coincide(String texto) {
    String n(String s) => s.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
    final q = n(texto);
    if (q.isEmpty) return true;
    return n(codigo).contains(q) || n(placa ?? '').contains(q) || n(tipo).contains(q);
  }

  static EquipoTanqueo? desde(Object? j) {
    if (j is! Map<String, dynamic> || j['id'] == null) return null;
    return EquipoTanqueo(
      id: j['id'] as String,
      codigo: j['codigo'] as String? ?? '',
      tipo: j['tipo'] as String? ?? '',
      esMenor: j['clase'] == 'menor',
      placa: j['placa'] as String?,
      unidad: j['unidad'] as String? ?? 'h',
      ultimaLectura: (j['ultima_lectura'] as num?)?.toDouble(),
      operadorId: j['operador_id'] as String?,
      operadorNombre: j['operador_nombre'] as String?,
      obraId: j['obra_id'] as String?,
    );
  }
}

/// Pedido de combustible pendiente (HU-14).
class SolicitudPendiente {
  const SolicitudPendiente({
    required this.clientId,
    required this.equipoId,
    required this.capturadoEn,
    required this.nota,
  });

  final String clientId;
  final String equipoId;
  final DateTime capturadoEn;
  final String? nota;

  static SolicitudPendiente? desde(Object? j) {
    if (j is! Map<String, dynamic>) return null;
    final cuando = DateTime.tryParse(j['capturado_en'] as String? ?? '');
    if (j['equipo_id'] == null || cuando == null) return null;
    return SolicitudPendiente(
      clientId: j['client_id'] as String? ?? '',
      equipoId: j['equipo_id'] as String,
      capturadoEn: cuando,
      nota: j['nota'] as String?,
    );
  }
}

class DatosCombustible {
  const DatosCombustible({
    required this.perfilId,
    required this.obraId,
    required this.obraNombre,
    required this.equipos,
    required this.solicitudes,
  });

  final String perfilId;
  final String? obraId;
  final String obraNombre;
  final List<EquipoTanqueo> equipos;

  /// Por antigüedad: la más vieja primero.
  final List<SolicitudPendiente> solicitudes;

  /// Primero los de su obra; los que están en otra obra salen al buscar.
  List<EquipoTanqueo> deMiObra() => [for (final e in equipos) if (obraId == null || e.obraId == null || e.obraId == obraId) e];

  EquipoTanqueo? equipo(String id) {
    for (final e in equipos) {
      if (e.id == id) return e;
    }
    return null;
  }

  static DatosCombustible? desde(Map<String, dynamic>? datos) {
    final perfil = datos?['perfil'];
    if (perfil is! Map<String, dynamic> || perfil['id'] == null) return null;
    final asignacion = datos!['asignacion'];
    final obra = asignacion is Map<String, dynamic> ? asignacion['obra'] : null;
    final equipos = datos['equipos'];
    final solicitudes = datos['solicitudes_pendientes'];
    return DatosCombustible(
      perfilId: perfil['id'] as String,
      obraId: obra is Map<String, dynamic> ? obra['id'] as String? : null,
      obraNombre: obra is Map<String, dynamic> ? obra['nombre'] as String? ?? '' : '',
      equipos: [
        if (equipos is List)
          for (final e in equipos) ?EquipoTanqueo.desde(e),
      ],
      solicitudes: [
        if (solicitudes is List)
          for (final s in solicitudes) ?SolicitudPendiente.desde(s),
      ]..sort((a, b) => a.capturadoEn.compareTo(b.capturadoEn)),
    );
  }
}
