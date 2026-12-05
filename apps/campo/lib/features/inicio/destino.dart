/// A qué pantalla manda el login (HU-01): "por ahora operador → control
/// diario; los demás roles ven 'próximamente'". Función pura (sin Flutter
/// ni Supabase) para poder probarla sin arrancar la app.
enum Destino {
  login,
  controlDiario,
  // Conductor de volqueta: por ahora solo el preoperacional (los viajes
  // llegan en S4).
  preoperacional,
  proximamente,
  panelAdmin,
  // Hay sesión pero nunca se guardó datos_campo en caché y no hay red
  // para pedirlo ahora: no hay con qué decidir la pantalla del rol.
  sinDatosSinSenal,
}

Destino decidirDestino({required bool haySesion, required String? rol}) {
  if (!haySesion) return Destino.login;
  if (rol == null) return Destino.sinDatosSinSenal;
  switch (rol) {
    case 'operador':
      return Destino.controlDiario;
    case 'volquetero':
      return Destino.preoperacional;
    case 'admin':
      return Destino.panelAdmin;
    default:
      return Destino.proximamente;
  }
}
