import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/adjuntos/adjuntos_repository.dart';
import '../../core/cola/cola_salida_repository.dart';
import '../../core/cola/espera_envio.dart';
import '../../core/cola/segundo_plano.dart';
import '../../core/datos_campo/asignacion_campo.dart';
import '../../core/db/app_database.dart';
import '../../core/providers.dart';
import '../../core/supabase/supabase_config.dart';

final novedadesRepositoryProvider = Provider<NovedadesRepository>((ref) {
  return NovedadesRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(colaSalidaRepositoryProvider),
    adjuntos: ref.watch(adjuntosRepositoryProvider),
    vaciarCola: () => ref.read(enviadorColaProvider).vaciar(),
    programarEnvio: programarEnvioEnSegundoPlano,
    quien: () => supabase.auth.currentUser?.id,
    traer: () async => await supabase.rpc('mis_novedades').timeout(const Duration(seconds: 20)) as Map<String, dynamic>,
  );
});

enum TipoNovedad {
  dano('dano', 'Daño de la máquina'),
  inconveniente('inconveniente', 'Otro inconveniente');

  const TipoNovedad(this.valor, this.etiqueta);
  final String valor;
  final String etiqueta;

  static TipoNovedad desdeValor(Object? v) => v == dano.valor ? dano : inconveniente;
}

/// En qué va una novedad: primero lo del celular, luego lo que decidió la
/// administradora.
enum EstadoNovedad { sinEnviar, noSeEnvio, reportada, bloqueada, corregida, resuelta, descartada }

/// Una novedad que reportó esta persona (HU-41).
class MiNovedad {
  const MiNovedad({
    required this.clientId,
    required this.tipo,
    required this.descripcion,
    required this.cuando,
    required this.estado,
    this.equipo,
    this.nota,
  });

  final String clientId;
  final TipoNovedad tipo;
  final String descripcion;
  final DateTime cuando;
  final EstadoNovedad estado;
  final String? equipo;

  /// Lo que escribió la administradora al resolverla o descartarla.
  final String? nota;

  static MiNovedad? desde(Map<String, dynamic> x) {
    final cuando = DateTime.tryParse('${x['abierta_en']}');
    if (x['client_id'] is! String || cuando == null) return null;
    return MiNovedad(
      clientId: x['client_id'] as String,
      tipo: TipoNovedad.desdeValor(x['tipo']),
      descripcion: x['descripcion'] as String? ?? '',
      cuando: cuando,
      equipo: x['equipo'] as String?,
      nota: x['nota_cierre'] as String?,
      estado: switch (x['resultado']) {
        'bloqueada' => EstadoNovedad.bloqueada,
        'corregida' => EstadoNovedad.corregida,
        'resuelta' => EstadoNovedad.resuelta,
        'descartada' => EstadoNovedad.descartada,
        _ => EstadoNovedad.reportada,
      },
    );
  }

  String get textoEstado {
    final n = nota == null || nota!.isEmpty ? '' : ': $nota';
    return switch (estado) {
      EstadoNovedad.sinEnviar => 'Sin enviar. Sale cuando haya señal.',
      EstadoNovedad.noSeEnvio => 'No se pudo enviar',
      EstadoNovedad.reportada => 'Enviada. La administradora la va a revisar.',
      EstadoNovedad.bloqueada => 'Equipo bloqueado. No lo opere.',
      EstadoNovedad.corregida => 'Reparada. Ya puede trabajar.',
      EstadoNovedad.resuelta => 'Resuelta$n',
      EstadoNovedad.descartada => 'Descartada$n',
    };
  }
}

/// La máquina de esta persona está bloqueada por una novedad de campo.
class BloqueoEquipo {
  const BloqueoEquipo({required this.equipo, required this.motivo});
  final String equipo;
  final String motivo;
}

/// Novedades desde el celular (HU-41). Reportar va por la cola de salida, como
/// todo reporte de campo: funciona sin señal. Lo que decidió la administradora
/// se trae con señal y queda guardado.
class NovedadesRepository {
  NovedadesRepository(
    this._db,
    this._cola, {
    required this.vaciarCola,
    required this.quien,
    required this.traer,
    this.adjuntos,
    this.programarEnvio,
    DateTime Function()? ahora,
    Uuid? uuid,
  })  : _ahora = ahora ?? DateTime.now,
        _uuid = uuid ?? const Uuid();

  static const tipo = 'novedad';
  static const maxFotos = 4;

  /// Lo que muestra la lista, igual que `mis_novedades`.
  static const ventana = Duration(days: 60);

  /// Fila aparte en la tabla de `datos_campo` (1) y "Mis reportes" (2): se
  /// borra junto con ellas al cerrar sesión.
  static const _idFila = 3;

  final AppDatabase _db;
  final ColaSalidaRepository _cola;
  final AdjuntosRepository? adjuntos;
  final Future<void> Function() vaciarCola;
  final Future<void> Function()? programarEnvio;
  final String? Function() quien;
  final Future<Map<String, dynamic>> Function() traer;
  final DateTime Function() _ahora;
  final Uuid _uuid;

  /// Guarda en el celular y trata de enviar. Devuelve true si ya salió.
  Future<bool> reportar({
    required AsignacionCampo asignacion,
    required TipoNovedad que,
    required String descripcion,
    List<String> fotos = const [],
  }) async {
    final instante = _ahora();
    final clientId = _uuid.v4();
    await _cola.encolar(
      clientId: clientId,
      tipo: tipo,
      payloadJson: jsonEncode({
        'client_id': clientId,
        // Respaldo: la máquina y la obra las pone el servidor (regla 2).
        'equipo_id': asignacion.equipoId,
        'obra_id': asignacion.obraId,
        'tipo': que.valor,
        'descripcion': descripcion.trim(),
        'capturado_en': instante.toUtc().toIso8601String(),
      }),
      capturadoEn: instante,
    );
    await adjuntos?.registrar(clientId, [
      for (var i = 0; i < fotos.length && i < maxFotos; i++)
        NuevoAdjunto(
          entidad: tipo,
          entidadClientId: clientId,
          categoria: 'foto',
          ruta: fotos[i],
          mime: 'image/jpeg',
          orden: i + 1,
        ),
    ]);
    await programarEnvio?.call();
    await intentarEnviar(tope: topeEsperaEnvio);
    return (await _cola.porClientId(clientId))?.estado == 'enviado';
  }

  Future<void> intentarEnviar({Duration? tope}) => vaciarSinFallar(vaciarCola, tope: tope);

  Future<void> reintentarFallidos() async {
    await _cola.reintentarFallidos();
    await intentarEnviar(tope: topeEsperaEnvio);
  }

  /// Trae del servidor y guarda. Lanza si no hay señal.
  Future<void> refrescar() async {
    final persona = quien();
    if (persona == null) return;
    final datos = await traer();
    // Si salió mientras llegaba, no se guarda: puede entrar otra persona.
    if (quien() != persona) return;
    await _db.into(_db.cacheDatosCampo).insertOnConflictUpdate(
          CacheDatosCampoCompanion.insert(id: const Value(_idFila), json: jsonEncode(datos), generadoEn: _ahora()),
        );
  }

  /// Las de esta persona, de la más nueva a la más vieja.
  Future<({List<MiNovedad> novedades, bool sinSenal})> obtener() async {
    var sinSenal = false;
    try {
      await refrescar();
    } catch (_) {
      sinSenal = true;
    }
    final datos = await _leer();
    final delServidor = [
      for (final x in (datos?['novedades'] as List?) ?? const [])
        if (x is Map<String, dynamic>) ?MiNovedad.desde(x),
    ];
    final conocidas = {for (final n in delServidor) n.clientId};
    final desde = _ahora().subtract(ventana);
    final locales = [
      for (final f in await _cola.deTipo(tipo))
        if (!conocidas.contains(f.clientId) && f.capturadoEn.isAfter(desde)) _local(f),
    ];
    return (novedades: [...locales, ...delServidor]..sort((a, b) => b.cuando.compareTo(a.cuando)), sinSenal: sinSenal);
  }

  MiNovedad _local(ColaSalidaData f) {
    final p = jsonDecode(f.payload) as Map<String, dynamic>;
    return MiNovedad(
      clientId: f.clientId,
      tipo: TipoNovedad.desdeValor(p['tipo']),
      descripcion: p['descripcion'] as String? ?? '',
      cuando: f.capturadoEn,
      estado: switch (f.estado) {
        'enviado' => EstadoNovedad.reportada,
        'fallido' => EstadoNovedad.noSeEnvio,
        _ => EstadoNovedad.sinEnviar,
      },
    );
  }

  /// Con lo último que trajo: también sirve sin señal.
  Future<BloqueoEquipo?> bloqueo() async {
    final b = (await _leer())?['bloqueo'];
    if (b is! Map<String, dynamic>) return null;
    return BloqueoEquipo(equipo: b['equipo'] as String? ?? '', motivo: b['motivo'] as String? ?? '');
  }

  Future<Map<String, dynamic>?> _leer() async {
    final fila = await (_db.select(_db.cacheDatosCampo)..where((t) => t.id.equals(_idFila))).getSingleOrNull();
    return fila == null ? null : jsonDecode(fila.json) as Map<String, dynamic>;
  }
}
