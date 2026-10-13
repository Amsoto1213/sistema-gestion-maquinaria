import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'cola_salida_repository.dart';

/// Vacía la cola de salida hacia Supabase. Un tipo nuevo (tanqueo, viaje...)
/// solo necesita una entrada aquí; el resto del mecanismo no cambia.
///
/// En S1 solo existe 'reporte_diario'. workmanager (reintento en segundo
/// plano, HU-18) llega en S2; por ahora se vacía al abrir la app y al
/// encolar un registro con red.
class EnviadorCola {
  EnviadorCola(this._cola, this._cliente);

  final ColaSalidaRepository _cola;
  final SupabaseClient _cliente;

  static const tablaPorTipo = {
    'reporte_diario': 'reportes_diarios',
  };

  Future<void> vaciar() async {
    final pendientes = await _cola.pendientes();
    for (final fila in pendientes) {
      final tabla = tablaPorTipo[fila.tipo];
      if (tabla == null) continue; // tipo aún sin enviador: se reintenta después
      try {
        final payload = jsonDecode(fila.payload) as Map<String, dynamic>;
        // on conflict (client_id) do nothing: reenviar nunca duplica.
        await _cliente.from(tabla).upsert(
              payload,
              onConflict: 'client_id',
              ignoreDuplicates: true,
            );
        await _cola.marcarEnviado(fila.clientId);
      } catch (e) {
        await _cola.marcarError(fila.clientId, e.toString());
      }
    }
  }
}
