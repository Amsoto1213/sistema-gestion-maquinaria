/// La "fecha" de un reporte es la de Colombia (CLAUDE.md, fecha_local()).
/// Colombia es UTC-5 todo el año (sin horario de verano).
DateTime instanteColombia(DateTime instante) =>
    instante.toUtc().subtract(const Duration(hours: 5));

/// `yyyy-MM-dd`, igual que la columna `fecha` de reportes_diarios.
String fechaColombia(DateTime instante) {
  final c = instanteColombia(instante);
  String dos(int n) => n.toString().padLeft(2, '0');
  return '${c.year}-${dos(c.month)}-${dos(c.day)}';
}

/// `dd/MM/yyyy` para mostrar.
String fechaColombiaLegible(DateTime instante) {
  final c = instanteColombia(instante);
  String dos(int n) => n.toString().padLeft(2, '0');
  return '${dos(c.day)}/${dos(c.month)}/${c.year}';
}
