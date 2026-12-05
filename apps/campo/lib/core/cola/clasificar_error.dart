import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Por qué falló un envío. Decide si el reintento cuenta contra el tope.
enum TipoError {
  /// Sin señal, tiempo agotado o servidor caído. Se reintenta siempre:
  /// no es culpa del reporte.
  red,

  /// La sesión venció o no se pudo renovar. Se reintenta cuando la persona
  /// vuelva a entrar o haya señal para renovarla; el reporte no se pierde.
  sesion,

  /// El servidor recibió el reporte y lo rechazó (permiso, dato inválido).
  /// Reintentar igual no lo arregla: cuenta contra el tope.
  servidor;

  /// ¿Cuenta como un intento fallido del reporte?
  bool get cuentaIntento => this == servidor;

  /// Mientras haya este error, los demás reportes fallarían igual:
  /// no vale la pena probar uno por uno.
  bool get detieneLaCola => this != servidor;
}

/// HTTP que significa "el servidor no pudo ahora", no "tu dato está mal".
const _codigosTransitorios = {'408', '429', '500', '502', '503', '504'};

TipoError clasificarError(Object error) {
  if (error is SocketException ||
      error is TimeoutException ||
      error is TlsException ||
      error is AuthRetryableFetchException) {
    return TipoError.red;
  }
  if (error is AuthException) return TipoError.sesion;
  if (error is PostgrestException) {
    final codigo = error.code ?? '';
    // 401 sin cuerpo JSON, o PGRST301/PGRST303 (JWT inválido o vencido).
    if (codigo == '401' || codigo.startsWith('PGRST30')) return TipoError.sesion;
    if (_codigosTransitorios.contains(codigo)) return TipoError.red;
    return TipoError.servidor;
  }
  if (error is FunctionException) {
    final codigo = '${error.status}';
    if (codigo == '401') return TipoError.sesion;
    if (_codigosTransitorios.contains(codigo)) return TipoError.red;
    return TipoError.servidor;
  }
  // package:http no es dependencia directa; su ClientException es lo que
  // lanza el cliente cuando no hay conexión.
  if (error.runtimeType.toString().contains('ClientException')) return TipoError.red;
  return TipoError.servidor;
}
