import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/config.dart';
import 'supabase_config.dart';
import 'usuario.dart';

/// Login por usuario, sin correo (CLAUDE.md, regla 6): Auth recibe
/// `<usuario>@<dominio_usuarios>`, que la persona nunca ve.
class AuthRepository {
  AuthRepository([SupabaseClient? cliente]) : _cliente = cliente ?? supabase;

  final SupabaseClient _cliente;

  Session? get sesionActual => _cliente.auth.currentSession;

  /// Con sesión previa, `supabase_flutter` la conserva aunque no haya red
  /// para renovarla (HU-01: "con sesión previa y sin red, entra").
  bool get haySesion => sesionActual != null;

  /// Lanza [UsuarioInvalidoException] sin llamar a la red si el usuario
  /// no tiene forma válida.
  Future<AuthResponse> iniciarSesion({
    required String usuario,
    required String clave,
  }) {
    final limpio = Usuario.normalizar(usuario);
    if (limpio == null) throw const UsuarioInvalidoException();
    return _cliente.auth.signInWithPassword(
      email: '$limpio@${Config.dominioUsuarios}',
      password: clave,
    );
  }

  Future<void> cerrarSesion() => _cliente.auth.signOut();
}
