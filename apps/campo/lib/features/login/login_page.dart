import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers.dart';
import '../../core/supabase/usuario.dart';
import '../../core/tema/marca_hyn.dart';
import '../inicio/app_router_gate.dart';

/// Por qué no se pudo entrar, en palabras. Decir "clave incorrecta" cuando lo
/// que falla es la señal hace que la persona pruebe claves en vano.
String mensajeDeEntrada(Object error) {
  if (error is AuthRetryableFetchException || error is! AuthException) {
    return 'No se pudo entrar. Revise la señal e intente de nuevo.';
  }
  if (error.code == 'user_banned') return 'Este usuario está desactivado. Hable con la administradora.';
  if (error.statusCode == '429') return 'Muchos intentos seguidos. Espere un minuto.';
  if (error.code == 'invalid_credentials' || error.statusCode == '400') return 'Usuario o clave incorrectos';
  return 'No se pudo entrar. Intente de nuevo.';
}

/// Pantalla de usuario y clave. Sin correo (CLAUDE.md regla 6): la persona
/// solo ve su usuario.
class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _usuarioCtrl = TextEditingController();
  final _claveCtrl = TextEditingController();
  bool _cargando = false;
  bool _verClave = false;
  String? _error;

  @override
  void dispose() {
    _usuarioCtrl.dispose();
    _claveCtrl.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).iniciarSesion(
            usuario: _usuarioCtrl.text,
            clave: _claveCtrl.text,
          );
    } on UsuarioInvalidoException {
      if (mounted) {
        setState(() {
          _error = 'Escriba solo su usuario (letras, números, puntos)';
          _cargando = false;
        });
      }
      return;
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = mensajeDeEntrada(e);
          _cargando = false;
        });
      }
      return;
    }

    if (!mounted) return;
    // La puerta trae los datos de esta persona y abre su pantalla, con la
    // pestaña de tanqueo si tiene permiso.
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => const AppRouterGate()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const MarcaHyn(),
                  const SizedBox(height: 32),
                  TextField(
                    controller: _usuarioCtrl,
                    decoration: const InputDecoration(labelText: 'Usuario'),
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _claveCtrl,
                    key: const Key('clave'),
                    decoration: InputDecoration(
                      labelText: 'Clave',
                      suffixIcon: IconButton(
                        key: const Key('ver-clave'),
                        onPressed: () => setState(() => _verClave = !_verClave),
                        icon: Icon(_verClave ? Icons.visibility_off : Icons.visibility),
                        tooltip: _verClave ? 'Ocultar la clave' : 'Ver la clave',
                      ),
                    ),
                    obscureText: !_verClave,
                    // A la vista, el teclado no debe corregirla ni aprenderla.
                    autocorrect: false,
                    enableSuggestions: false,
                    onSubmitted: (_) => _entrar(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: const TextStyle(color: Colors.red)),
                  ],
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      onPressed: _cargando ? null : _entrar,
                      child: _cargando
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Entrar'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
