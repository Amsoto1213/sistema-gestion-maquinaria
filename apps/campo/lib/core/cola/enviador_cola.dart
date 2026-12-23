import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../adjuntos/enviador_adjuntos.dart';
import '../db/app_database.dart';
import 'clasificar_error.dart';
import 'cola_salida_repository.dart';

/// Manda un registro a su destino (tabla o `rpc:función`, ver
/// [EnviadorCola.tablaPorTipo]). Lanza si el servidor no lo recibió.
typedef EnviarFila = Future<void> Function(String tabla, Map<String, dynamic> payload);

/// Lo que el celular le cuenta al servidor cuando rechazó un reporte, para
/// que la administradora se entere aunque el reporte no haya llegado.
class AvisoRechazo {
  const AvisoRechazo({
    required this.clientId,
    required this.tipo,
    required this.error,
    required this.intentos,
    required this.detenido,
    required this.datos,
    required this.capturadoEn,
  });

  final String clientId;
  final String tipo;
  final String error;
  final int intentos;

  /// Llegó al tope: el celular ya no reintenta solo.
  final bool detenido;

  /// Lo que la persona llenó (el payload de la cola).
  final Map<String, dynamic> datos;
  final DateTime capturadoEn;

  Map<String, dynamic> aFila() => {
        'client_id': clientId,
        'tipo': tipo,
        'error': error,
        'intentos': intentos,
        'detenido': detenido,
        'datos': datos,
        'capturado_en': capturadoEn.toUtc().toIso8601String(),
      };
}

/// Registra el aviso en el servidor. Lanza si no llegó.
typedef AvisarRechazo = Future<void> Function(AvisoRechazo aviso);

/// Avisa en el celular que un reporte quedó sin poder enviarse.
typedef NotificarNoEnviado = Future<void> Function(ColaSalidaData fila);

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
  EnviadorCola(
    this._cola,
    this._enviar, {
    this._avisar,
    this._notificar,
    this._adjuntos,
    DateTime Function()? ahora,
  }) : _ahora = ahora ?? DateTime.now;

  /// El envío real: `on conflict (client_id) do nothing`, así que mandar el
  /// mismo reporte dos veces deja una sola fila (CLAUDE.md, regla 1).
  /// El aviso de un rechazo va a `envios_fallidos`, una fila por reporte.
  factory EnviadorCola.supabase(
    ColaSalidaRepository cola,
    SupabaseClient cliente, {
    NotificarNoEnviado? notificar,
    EnviadorAdjuntos? adjuntos,
  }) {
    return EnviadorCola(
      cola,
      (destino, payload) async {
        await renovarSesionSiVencio(cliente);
        if (destino.startsWith(prefijoRpc)) {
          // La función es idempotente por client_id (p. ej.
          // enviar_preoperacional devuelve el existente con duplicado: true).
          await cliente
              .rpc(destino.substring(prefijoRpc.length), params: {'p': payload})
              .timeout(const Duration(seconds: 30));
          return;
        }
        await cliente
            .from(destino)
            .upsert(payload, onConflict: 'client_id', ignoreDuplicates: true)
            // Sin tope, una red a medias deja la tarea colgada.
            .timeout(const Duration(seconds: 30));
      },
      avisar: (aviso) async {
        await cliente
            .from('envios_fallidos')
            .upsert(aviso.aFila(), onConflict: 'client_id')
            .timeout(const Duration(seconds: 15));
      },
      notificar: notificar,
      adjuntos: adjuntos,
    );
  }

  final ColaSalidaRepository _cola;
  final EnviarFila _enviar;
  final AvisarRechazo? _avisar;
  final NotificarNoEnviado? _notificar;

  /// Fotos y firmas (HU-19): suben después de los reportes, en la misma pasada.
  final EnviadorAdjuntos? _adjuntos;
  final DateTime Function() _ahora;

  Future<ResultadoVaciado>? _enCurso;

  /// Destino de cada tipo de la cola: una tabla (insert con
  /// `on conflict (client_id) do nothing`) o, con [prefijoRpc], una función
  /// que recibe el payload como `p` (cabecera e ítems en una transacción).
  static const tablaPorTipo = {
    'reporte_diario': 'reportes_diarios',
    'preoperacional': '${prefijoRpc}enviar_preoperacional',
    'solicitud_combustible': 'solicitudes_combustible',
    'viaje_material': 'viajes_material',
    'tanqueo': 'tanqueos',
    'firma_obra': '${prefijoRpc}firmar_por_obra',
    'novedad': '${prefijoRpc}reportar_novedad',
  };

  static const prefijoRpc = 'rpc:';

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
      // Lo tiene otra pasada (app y WorkManager a la vez) o aún está en la
      // espera tras un rechazo: lo toma una pasada posterior.
      if (!await _cola.reclamar(fila.clientId, _ahora(), esperaTrasRechazo: esperaTrasRechazo)) {
        // Si lo tiene otra pasada, puede fallar (sin señal, sesión vencida):
        // la tarea de fondo no debe darse por terminada, o Android no la
        // repite hasta la periódica (en la prueba, 40 min después).
        final actual = await _cola.porClientId(fila.clientId);
        if (actual?.enviandoDesde != null) porReintentar++;
        continue;
      }
      try {
        final payload = jsonDecode(fila.payload) as Map<String, dynamic>;
        await _enviar(tabla, payload);
        await _cola.marcarEnviado(fila.clientId);
        enviados++;
      } catch (e) {
        final tipo = clasificarError(e);
        await _cola.marcarError(
          fila.clientId,
          e.toString(),
          cuentaIntento: tipo.cuentaIntento,
          ahora: _ahora(),
        );
        if (tipo.cuentaIntento) {
          final actual = await _cola.porClientId(fila.clientId);
          if (actual != null) {
            final detenido = actual.estado == 'fallido';
            await _avisarSinFallar(actual);
            if (detenido) {
              fallidos++;
              await _notificarSinFallar(actual);
            }
          }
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
    // Avisos de `fallido` que no alcanzaron a salir (p. ej., se fue la señal
    // justo después del rechazo). Sin esto, la administradora vería
    // "reintentando" para siempre.
    if (porReintentar == 0) {
      for (final fila in await _cola.fallidosSinAvisar()) {
        await _avisarSinFallar(fila);
      }
      // Con señal: ahora los adjuntos de los reportes que ya llegaron.
      final adjuntos = _adjuntos;
      if (adjuntos != null) {
        try {
          porReintentar += (await adjuntos.vaciar()).porReintentar;
        } catch (_) {
          porReintentar++; // p. ej. la base local ocupada: la próxima pasada
        }
      }
    }
    return ResultadoVaciado(
      enviados: enviados,
      porReintentar: porReintentar,
      fallidos: fallidos,
    );
  }

  /// Tras un rechazo del servidor, espera antes del siguiente intento. Al
  /// volver la señal Android avisa varias veces seguidas (datos, wifi...) y
  /// cada pasada gastaría un intento: con la espera, los 5 intentos quedan
  /// repartidos (en la práctica, la tarea de cada 15 min). "Reintentar" la
  /// borra. La revisa [ColaSalidaRepository.reclamar] en el mismo paso que
  /// aparta el reporte, para que valga también entre la app y WorkManager.
  /// Corta a propósito: los avisos de red llegan en segundos, y una espera
  /// larga hacía que la tarea de 15 min (que Android corre con holgura) se
  /// saltara pasadas: en la prueba, 31 min entre un intento y otro.
  static const esperaTrasRechazo = Duration(minutes: 2);

  /// El aviso es un extra: si falla, el reporte sigue igual en la cola y el
  /// aviso se reintenta en el próximo rechazo o en la próxima pasada.
  Future<void> _avisarSinFallar(ColaSalidaData fila) async {
    final avisar = _avisar;
    if (avisar == null) return;
    try {
      final error = fila.ultimoError ?? '';
      await avisar(AvisoRechazo(
        clientId: fila.clientId,
        tipo: fila.tipo,
        error: error.length > 500 ? error.substring(0, 500) : error,
        intentos: fila.intentos,
        detenido: fila.estado == 'fallido',
        datos: jsonDecode(fila.payload) as Map<String, dynamic>,
        capturadoEn: fila.capturadoEn,
      ));
      await _cola.marcarAvisado(fila.clientId, _ahora());
    } catch (_) {}
  }

  Future<void> _notificarSinFallar(ColaSalidaData fila) async {
    try {
      await _notificar?.call(fila);
    } catch (_) {}
  }
}

/// Al abrir la app, supabase_flutter carga la sesión guardada y la renueva
/// después, sin esperar: si el permiso (1 h) ya venció, el envío fallaría por
/// sesión y nada lo repetiría al renovarse. Varias llamadas a la vez comparten
/// la misma renovación.
Future<void> renovarSesionSiVencio(SupabaseClient cliente) async {
  final sesion = cliente.auth.currentSession;
  if (sesion != null && sesion.isExpired) {
    await cliente.auth.refreshSession().timeout(const Duration(seconds: 15));
  }
}
