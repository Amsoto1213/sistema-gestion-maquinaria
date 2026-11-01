import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'clasificar_error.dart';
import 'cola_salida_repository.dart';

/// Manda un registro a su tabla. Lanza si el servidor no lo recibió.
typedef EnviarFila = Future<void> Function(String tabla, Map<String, dynamic> payload);

/// Cómo terminó una pasada por la cola.
class ResultadoVaciado {
  const ResultadoVaciado({
    this.enviados = 0,
    this.porReintentar = 0,
    this.fallidos = 0,
  });

  final int enviados;

  /// Quedaron por falta de señal o de sesión: hay que volver a intentar.
  final int porReintentar;

  /// Pasaron a `fallido` en esta pasada.
  final int fallidos;

  /// WorkManager reintenta con espera solo si es false.
  bool get completo => porReintentar == 0;
}

/// Vacía la cola de salida hacia Supabase. Un tipo nuevo (tanqueo, viaje...)
/// solo necesita una entrada en [tablaPorTipo]; el resto no cambia.
///
/// Lo llaman la app abierta (al abrir, al enviar, al volver la red) y la
/// tarea de segundo plano de WorkManager (`segundo_plano.dart`), que corre
/// aunque la app esté cerrada.
class EnviadorCola {
  EnviadorCola(this._cola, this._enviar);

  /// El envío real: `on conflict (client_id) do nothing`, así que mandar el
  /// mismo reporte dos veces deja una sola fila (CLAUDE.md, regla 1).
  factory EnviadorCola.supabase(ColaSalidaRepository cola, SupabaseClient cliente) {
    return EnviadorCola(cola, (tabla, payload) async {
      await cliente
          .from(tabla)
          .upsert(payload, onConflict: 'client_id', ignoreDuplicates: true)
          // Sin tope, una red a medias deja la tarea colgada.
          .timeout(const Duration(seconds: 30));
    });
  }

  final ColaSalidaRepository _cola;
  final EnviarFila _enviar;

  Future<ResultadoVaciado>? _enCurso;

  static const tablaPorTipo = {
    'reporte_diario': 'reportes_diarios',
  };

  /// Si ya hay una pasada en marcha (la app y el listener de red la piden a
  /// la vez), se espera esa misma en vez de empezar otra.
  Future<ResultadoVaciado> vaciar() {
    return _enCurso ??= _vaciar().whenComplete(() => _enCurso = null);
  }

  Future<ResultadoVaciado> _vaciar() async {
    var enviados = 0;
    var porReintentar = 0;
    var fallidos = 0;
    final pendientes = await _cola.pendientes();
    for (var i = 0; i < pendientes.length; i++) {
      final fila = pendientes[i];
      final tabla = tablaPorTipo[fila.tipo];
      if (tabla == null) continue; // tipo aún sin enviador: se reintenta después
      try {
        final payload = jsonDecode(fila.payload) as Map<String, dynamic>;
        await _enviar(tabla, payload);
        await _cola.marcarEnviado(fila.clientId);
        enviados++;
      } catch (e) {
        final tipo = clasificarError(e);
        await _cola.marcarError(fila.clientId, e.toString(), cuentaIntento: tipo.cuentaIntento);
        if (tipo.cuentaIntento) {
          final actual = await _cola.porClientId(fila.clientId);
          if (actual?.estado == 'fallido') fallidos++;
        } else {
          porReintentar++;
        }
        if (tipo.detieneLaCola) {
          // Sin señal o sin sesión, los demás fallarían igual: no se espera
          // el tiempo agotado de cada uno. Quedan como estaban.
          porReintentar += pendientes
              .skip(i + 1)
              .where((f) => tablaPorTipo.containsKey(f.tipo))
              .length;
          break;
        }
      }
    }
    return ResultadoVaciado(
      enviados: enviados,
      porReintentar: porReintentar,
      fallidos: fallidos,
    );
  }
}
