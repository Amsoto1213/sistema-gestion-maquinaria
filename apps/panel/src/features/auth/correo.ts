// Login sin correo (CLAUDE.md, regla 6): la administradora escribe su usuario
// y Auth recibe `<usuario>@<dominio_usuarios>`, igual que la app de campo
// (apps/campo/lib/core/supabase/usuario.dart).

/// Mismo patrón que `perfiles.usuario` en la base.
const PATRON_USUARIO = /^[a-z0-9._-]{3,30}$/;

/** Quita espacios y pasa a minúsculas; `null` si no tiene forma de usuario. */
export function normalizarUsuario(entrada: string): string | null {
  const limpio = entrada.trim().toLowerCase();
  return PATRON_USUARIO.test(limpio) ? limpio : null;
}

export function correoSintetico(usuario: string, dominio: string): string {
  return `${usuario}@${dominio}`;
}
