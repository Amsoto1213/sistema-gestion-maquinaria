/// Valores que cambian por entorno (dev/prod), compilados con --dart-define.
/// Ninguno es secreto de servidor: la anon key solo sirve con RLS activo
/// (CLAUDE.md: "Nunca la service role key en apps/").
class Config {
  const Config._();

  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  /// Clave publicable (antes "anon key"): sb_publishable_... en proyectos
  /// nuevos de Supabase. No es secreta; depende de RLS, no de ocultarla.
  static const supabasePublishableKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  /// Debe coincidir con el parámetro `dominio_usuarios` de la base
  /// (supabase/migrations/20261012000800_datos_referencia.sql). La app no
  /// puede leerlo de la base antes de iniciar sesión (RLS), así que va aquí.
  static const dominioUsuarios = String.fromEnvironment(
    'DOMINIO_USUARIOS',
    defaultValue: 'hyn.local',
  );

  static bool get configurado =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;
}
