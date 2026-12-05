import 'dart:async';
import 'dart:io';

import 'package:campo/core/cola/clasificar_error.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('sin señal o tiempo agotado es error de red', () {
    expect(clasificarError(const SocketException('sin red')), TipoError.red);
    expect(clasificarError(TimeoutException('lento')), TipoError.red);
    expect(clasificarError(AuthRetryableFetchException()), TipoError.red);
  });

  test('servidor caído es error de red, no culpa del reporte', () {
    for (final codigo in ['500', '502', '503', '504', '429', '408']) {
      expect(
        clasificarError(PostgrestException(message: 'x', code: codigo)),
        TipoError.red,
        reason: codigo,
      );
    }
  });

  test('sesión vencida no es culpa del reporte', () {
    expect(clasificarError(const PostgrestException(message: 'x', code: '401')), TipoError.sesion);
    expect(
      clasificarError(const PostgrestException(message: 'JWT expired', code: 'PGRST303')),
      TipoError.sesion,
    );
    expect(clasificarError(const AuthException('sin sesión')), TipoError.sesion);
  });

  test('un rechazo del servidor cuenta intento', () {
    expect(
      clasificarError(const PostgrestException(message: 'RLS', code: '42501')),
      TipoError.servidor,
    );
    expect(
      clasificarError(const PostgrestException(message: 'fk', code: '23503')),
      TipoError.servidor,
    );
    expect(clasificarError(const FormatException('payload dañado')), TipoError.servidor);
  });

  test('solo el error del servidor gasta intentos; los demás detienen la cola', () {
    expect(TipoError.servidor.cuentaIntento, isTrue);
    expect(TipoError.servidor.detieneLaCola, isFalse);
    expect(TipoError.red.cuentaIntento, isFalse);
    expect(TipoError.red.detieneLaCola, isTrue);
    expect(TipoError.sesion.cuentaIntento, isFalse);
    expect(TipoError.sesion.detieneLaCola, isTrue);
  });

  test('subir-adjunto: 401 es sesión, 502 es red y 400 es rechazo', () {
    expect(clasificarError(FunctionException(status: 401)), TipoError.sesion);
    expect(clasificarError(FunctionException(status: 502)), TipoError.red);
    expect(clasificarError(FunctionException(status: 400)), TipoError.servidor);
  });
}
