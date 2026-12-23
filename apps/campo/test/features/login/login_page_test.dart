import 'package:campo/core/cola/cola_salida_repository.dart';
import 'package:campo/core/datos_campo/datos_campo_repository.dart';
import 'package:campo/core/db/app_database.dart';
import 'package:campo/core/providers.dart';
import 'package:campo/core/supabase/auth_repository.dart';
import 'package:campo/features/inicio/cerrar_sesion.dart';
import 'package:campo/features/login/login_page.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _AuthFalso implements AuthRepository {
  bool sesion = true;
  Object? fallaAlSalir;
  Object? fallaAlEntrar;
  final entradas = <String>[];
  @override
  bool get haySesion => sesion;
  @override
  Future<void> cerrarSesion() async {
    sesion = false; // supabase borra la sesión local antes de avisar al servidor
    if (fallaAlSalir != null) throw fallaAlSalir!;
  }

  @override
  Future<AuthResponse> iniciarSesion({required String usuario, required String clave}) async {
    if (fallaAlEntrar != null) throw fallaAlEntrar!;
    entradas.add(usuario);
    sesion = true;
    return AuthResponse();
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _DatosFalsos implements DatosCampoRepository {
  bool limpio = false;
  @override
  Future<void> limpiarCache() async => limpio = true;
  @override
  Future<Map<String, dynamic>?> obtener() async => {'perfil': {'rol': 'admin'}};
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  testWidgets('sale uno sin señal y entra otro en el mismo celular', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final auth = _AuthFalso()..fallaAlSalir = AuthRetryableFetchException();
    final datos = _DatosFalsos();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        datosCampoRepositoryProvider.overrideWithValue(datos),
        colaSalidaRepositoryProvider.overrideWithValue(ColaSalidaRepository(db)),
      ],
      child: MaterialApp(
        home: Consumer(
          builder: (context, ref, _) =>
              Scaffold(body: TextButton(onPressed: () => cerrarSesionSegura(context, ref), child: const Text('Salir'))),
        ),
      ),
    ));
    await tester.tap(find.text('Salir'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);
    expect(datos.limpio, isTrue);

    auth.fallaAlEntrar = AuthRetryableFetchException();
    await tester.enterText(find.widgetWithText(TextField, 'Usuario'), 'otro');
    await tester.enterText(find.byKey(const Key('clave')), 'x');
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Revise la señal'), findsOneWidget);

    auth.fallaAlEntrar = null;
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(auth.entradas, ['otro']);
    expect(find.byType(LoginPage), findsNothing);
    expect(find.text('Panel web'), findsOneWidget);
  });

  test('el mensaje dice la causa', () {
    expect(mensajeDeEntrada(const AuthException('', statusCode: '400', code: 'invalid_credentials')), 'Usuario o clave incorrectos');
    expect(mensajeDeEntrada(const AuthException('', statusCode: '400', code: 'user_banned')), contains('desactivado'));
    expect(mensajeDeEntrada(const AuthException('', statusCode: '429')), contains('Espere'));
    expect(mensajeDeEntrada(Exception('red')), contains('señal'));
  });

  testWidgets('la clave empieza oculta y el ojo la deja ver y ocultar', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: LoginPage())));
    bool oculta() => tester.widget<TextField>(find.byKey(const Key('clave'))).obscureText;
    await tester.enterText(find.byKey(const Key('clave')), 'Secreta1');
    expect(oculta(), isTrue);
    await tester.tap(find.byKey(const Key('ver-clave')));
    await tester.pump();
    expect(oculta(), isFalse);
    expect(find.text('Secreta1'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ver-clave')));
    await tester.pump();
    expect(oculta(), isTrue);
  });
}
