/// Lo más que una pantalla espera a la red después de guardar. El reporte ya
/// quedó en el celular: con buena señal alcanza a salir y se dice "enviado";
/// si no, sigue subiendo por detrás sin dejar el botón ocupado.
const topeEsperaEnvio = Duration(seconds: 3);

/// Vacía la cola sin fallar. Con [tope], deja de esperar (el envío sigue).
Future<void> vaciarSinFallar(Future<void> Function() vaciar, {Duration? tope}) async {
  try {
    final envio = vaciar();
    await (tope == null ? envio : envio.timeout(tope));
  } catch (_) {} // sin señal o demorado: sigue en la cola
}
