/// Novedades del día (enum `novedad_diaria` en la base). `valor` es lo que
/// viaja al servidor; `etiqueta`, lo que ve la persona.
enum NovedadDiaria {
  varado('varado', 'Varado'),
  varadoCombustible('varado_combustible', 'Varado por combustible'),
  pinchado('pinchado', 'Pinchado'),
  mantenimiento('mantenimiento', 'Mantenimiento'),
  // Horas perdidas que el MTO-PRC-003 pide separar de las trabajadas.
  lluvia('lluvia', 'Lluvia'),
  sinAcceso('sin_acceso', 'Sin acceso'),
  sinFrente('sin_frente', 'Sin frente de trabajo'),
  otro('otro', 'Otro');

  const NovedadDiaria(this.valor, this.etiqueta);
  final String valor;
  final String etiqueta;

  static NovedadDiaria? desdeValor(String valor) {
    for (final n in values) {
      if (n.valor == valor) return n;
    }
    return null;
  }
}

/// Únicas novedades que admite el control diario de un equipo NO APTO.
const novedadesPermitidasNoApto = {NovedadDiaria.varado, NovedadDiaria.mantenimiento};

class ResultadoControl {
  const ResultadoControl.ok({required this.lecturaFinal, required this.trabajado})
      : error = null;
  const ResultadoControl.error(this.error)
      : lecturaFinal = null,
        trabajado = null;

  final String? error;
  final double? lecturaFinal;

  /// Final menos anterior (null si no hay lectura anterior).
  final double? trabajado;

  bool get esValido => error == null;
}

final RegExp _formatoLectura = RegExp(r'^\d{1,8}([.,]\d)?$');

/// 1250 o 1250,5 → número. Null si no tiene forma de lectura (un decimal).
double? leerLectura(String texto) {
  final t = texto.trim();
  if (!_formatoLectura.hasMatch(t)) return null;
  return double.tryParse(t.replaceAll(',', '.'));
}

/// 1250.0 → "1250"; 1250.5 → "1250,5".
String formatoLectura(double v) {
  final texto = v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
  return texto.replaceAll('.', ',');
}

/// Validación de la app (HU-11): final ≥ anterior y, en horas, ≤ 24 h de
/// diferencia. El servidor vuelve a validar y marca a revisar; aquí se evita
/// el error de digitación antes de enviar.
ResultadoControl validarControlDiario({
  required String lecturaTexto,
  required double? lecturaAnterior,
  required String unidad,
  required double maxHoras,
  required Set<NovedadDiaria> novedades,
  required String otroTexto,
  bool equipoNoApto = false,
  bool hayActividades = false,
  int? actividadId,
  bool actividadOtra = false,
  String actividadOtraTexto = '',
  bool huboStandby = false,
  String horasStandbyTexto = '',
}) {
  if (lecturaTexto.trim().isEmpty) {
    return const ResultadoControl.error('Escriba la lectura final.');
  }
  final lectura = leerLectura(lecturaTexto);
  if (lectura == null) {
    return const ResultadoControl.error('Use solo números y un decimal. Ejemplo: 1250,5');
  }
  double? trabajado;
  if (lecturaAnterior != null) {
    if (lectura < lecturaAnterior) {
      return ResultadoControl.error(
        'Es menor que la anterior (${formatoLectura(lecturaAnterior)}). Revísela.',
      );
    }
    trabajado = double.parse((lectura - lecturaAnterior).toStringAsFixed(1));
    if (unidad == 'h' && trabajado > maxHoras) {
      return ResultadoControl.error(
        'Son más de ${maxHoras.toStringAsFixed(0)} h desde la anterior. Revísela.',
      );
    }
  }
  // HU-38: el recibo de horas lleva cuántas fueron de standby.
  if (huboStandby) {
    final horas = leerLectura(horasStandbyTexto);
    if (horas == null || horas <= 0) {
      return const ResultadoControl.error('Escriba cuántas horas de standby. Ejemplo: 2,5');
    }
    if (horas > 24) return const ResultadoControl.error('Las horas de standby no pasan de 24.');
  }
  // Con el preoperacional de hoy en NO APTO el equipo no debió trabajar:
  // el día solo se reporta como varado o en mantenimiento (HU-11, regla
  // que el servidor también aplica).
  if (equipoNoApto &&
      (novedades.isEmpty || !novedades.every(novedadesPermitidasNoApto.contains))) {
    return const ResultadoControl.error(
        'El equipo quedó NO APTO hoy: marque solo Varado o Mantenimiento.');
  }
  if (novedades.contains(NovedadDiaria.otro) && otroTexto.trim().isEmpty) {
    return const ResultadoControl.error('Cuéntenos qué pasó en "Otro".');
  }
  // Actividad (MTO-PRC-003): obligatoria si el equipo trabajó normal. Un día
  // con novedad (lluvia, varado…) o NO APTO puede ir sin actividad.
  if (actividadOtra && actividadOtraTexto.trim().isEmpty) {
    return const ResultadoControl.error('Escriba cuál fue la actividad en "Otra".');
  }
  if (hayActividades && !equipoNoApto && novedades.isEmpty && actividadId == null && !actividadOtra) {
    return const ResultadoControl.error('Escoja la actividad del día.');
  }
  return ResultadoControl.ok(lecturaFinal: lectura, trabajado: trabajado);
}
