import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/config.dart';
import 'supabase_config.dart';

/// Login por usuario, sin correo (CLAUDE.md, regla 6): Auth recibe
/// `<usuario>@<dominio_usuarios>`, que la persona nunca ve.
///
/// Mínimo para T-04 (validar que el APK inicia sesión); HU-01 completa la
/// normalización fina, los mensajes de error y la entrada sin red.
class AuthRepository {
  AuthRepository([SupabaseClient? cliente]) : _cliente = cliente ?? supabase;

  final SupabaseClient _cliente;

  Session? get sesionActual => _cliente.auth.currentSession;

  String _correoSintetico(String usuario) =>
      '${usuario.trim().toLowerCase()}@${Config.dominioUsuarios}';

  Future<AuthResponse> iniciarSesion({
    required String usuario,
    required String clave,
  }) {
    return _cliente.auth.signInWithPassword(
      email: _correoSintetico(usuario),
      password: clave,
    );
  }

  Future<void> cerrarSesion() => _cliente.auth.signOut();
}
