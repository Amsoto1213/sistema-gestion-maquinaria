/// Actividad del control diario (tabla `actividades`).
class Actividad {
  const Actividad(this.id, this.nombre);
  final int id;
  final String nombre;
}

/// Lo que el control diario necesita de `datos_campo`: obra, equipo y la
/// lectura anterior. Se arma desde el JSON cacheado, así funciona sin señal.
class AsignacionCampo {
  const AsignacionCampo({
    required this.operadorId,
    required this.obraId,
    required this.obraNombre,
    required this.equipoId,
    required this.equipoCodigo,
    required this.equipoDescripcion,
    required this.unidad,
    required this.lecturaAnterior,
    required this.maxHoras,
    this.actividades = const [],
    this.equipoTipo,
  });

  final String operadorId;
  final String? obraId;
  final String obraNombre;
  final String equipoId;
  final String equipoCodigo;
  final String equipoDescripcion;

  /// Código del tipo ('EXCAVADORA'): decide qué ítems configurables aplican.
  final String? equipoTipo;

  /// 'h', 'km' o 'ninguna'.
  final String unidad;

  /// Último final reportado del equipo (o su lectura base). Null en el
  /// primer reporte de un equipo sin lectura base.
  final double? lecturaAnterior;
  final double maxHoras;

  /// Lista corta de actividades (vacía en un caché viejo: entonces no se pide).
  final List<Actividad> actividades;

  bool get esHoras => unidad == 'h';

  /// Null si la persona no tiene equipo asignado (o no hay datos).
  static AsignacionCampo? desde(Map<String, dynamic>? datos) {
    if (datos == null) return null;
    final perfil = datos['perfil'];
    final asignacion = datos['asignacion'];
    if (perfil is! Map<String, dynamic> || asignacion is! Map<String, dynamic>) {
      return null;
    }
    final equipo = asignacion['equipo'];
    if (equipo is! Map<String, dynamic> || equipo['id'] == null) return null;
    final obra = asignacion['obra'];
    final parametros = datos['parametros'];

    double? numero(Object? v) => v is num ? v.toDouble() : null;

    final partes = [equipo['marca'], equipo['linea']]
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty);

    return AsignacionCampo(
      operadorId: perfil['id'] as String,
      obraId: obra is Map<String, dynamic> ? obra['id'] as String? : null,
      // Sin obra: vehículo que anda por varias obras (la obra la pone el servidor).
      obraNombre: obra is Map<String, dynamic> ? obra['nombre'] as String? ?? '' : 'Sin obra fija',
      equipoId: equipo['id'] as String,
      equipoCodigo: equipo['codigo'] as String? ?? '',
      equipoDescripcion: partes.join(' '),
      equipoTipo: equipo['tipo'] as String?,
      unidad: equipo['unidad'] as String? ?? 'h',
      lecturaAnterior: numero(equipo['ultima_lectura']) ?? numero(equipo['lectura_base']),
      maxHoras: parametros is Map<String, dynamic>
          ? numero(parametros['max_horas_dia']) ?? 24
          : 24,
      actividades: [
        for (final a in (datos['actividades'] as List?) ?? const [])
          if (a is Map<String, dynamic> && a['id'] is num && a['nombre'] is String)
            Actividad((a['id'] as num).toInt(), a['nombre'] as String),
      ],
    );
  }
}
