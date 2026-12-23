/// A qué pantalla manda el login (HU-01), según el rol. Función pura (sin Flutter
/// ni Supabase) para poder probarla sin arrancar la app.
enum Destino {
  login,
  controlDiario,
  // Conductor de volqueta: inicio con preoperacional y viajes (HU-15).
  conductor,
  // Encargado de combustible: tanqueos y pedidos pendientes (HU-13, HU-14).
  combustible,
  // Mecánico: solo el preoperacional de su máquina, y tanqueo si lo autorizan.
  mecanico,
  // Rol creado después de esta versión de la app.
  actualizar,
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
      return Destino.conductor;
    case 'combustible':
      return Destino.combustible;
    case 'admin':
      return Destino.panelAdmin;
    case 'mecanico':
      return Destino.mecanico;
    default:
      // Un rol que esta versión no conoce.
      return Destino.actualizar;
  }
}
