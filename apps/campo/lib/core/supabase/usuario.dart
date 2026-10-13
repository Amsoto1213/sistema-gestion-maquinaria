/// Normaliza y valida un nombre de usuario como lo exige la base
/// (`perfiles.usuario check ... '^[a-z0-9._-]{3,30}$'` en
/// supabase/migrations/20261012000200_catalogos.sql). La persona solo ve
/// su usuario; Auth recibe `<usuario>@<dominio_usuarios>` (CLAUDE.md regla 6).
class Usuario {
  const Usuario._();

  static final RegExp _patron = RegExp(r'^[a-z0-9._-]{3,30}$');

  /// Quita espacios y pasa a minúsculas. `null` si no calza el patrón de
  /// la base, para avisar sin gastar una llamada de red.
  static String? normalizar(String entrada) {
    final limpio = entrada.trim().toLowerCase();
    if (!_patron.hasMatch(limpio)) return null;
    return limpio;
  }
}

/// El texto escrito no tiene forma de usuario válido (vacío, con espacios
/// internos, caracteres raros, etc.).
class UsuarioInvalidoException implements Exception {
  const UsuarioInvalidoException();
}
