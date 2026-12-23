import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/datos_campo/datos_campo_repository.dart';
import '../../core/providers.dart';
import '../../core/supabase/usuario.dart';
import '../../core/tema/marca_hyn.dart';
import '../inicio/destino.dart';
import '../control_diario/control_diario_page.dart';
import '../inicio/pantalla_simple.dart';
import '../tanqueos/inicio_combustible_page.dart';
import '../viajes/inicio_conductor_page.dart';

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
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Usuario o clave incorrectos';
          _cargando = false;
        });
      }
      return;
    }

    // Ya hay sesión: entrar siempre necesitó red, así que de una vez se
    // trae y cachea datos_campo. Si justo ahora falla, se usa lo que ya
    // hubiera guardado (no debería pasar en un primer login).
    final repo = ref.read(datosCampoRepositoryProvider);
    Map<String, dynamic>? datos;
    try {
      datos = await repo.refrescar();
    } catch (_) {
      datos = await repo.leerCache();
    }
    if (!mounted) return;
    setState(() => _cargando = false);
    _irA(decidirDestino(haySesion: true, rol: DatosCampoRepository.rolDe(datos)));
  }

  void _irA(Destino destino) {
    final Widget pantalla = switch (destino) {
      Destino.controlDiario => const ControlDiarioPage(),
      Destino.conductor => const InicioConductorPage(),
      Destino.combustible => const InicioCombustiblePage(),
      Destino.panelAdmin => const PantallaSimple(
          titulo: 'Panel web',
          mensaje:
              'Entre al panel desde un computador: esta app es para el equipo de campo.',
        ),
      Destino.proximamente => const PantallaSimple(
          titulo: 'Próximamente',
          mensaje: 'Esta pantalla llega en un sprint futuro.',
        ),
      Destino.sinDatosSinSenal || Destino.login => const PantallaSimple(
          titulo: 'Sin datos',
          mensaje:
              'No se pudo traer su información. Verifique la señal e intente entrar de nuevo.',
        ),
    };
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => pantalla),
    );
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
