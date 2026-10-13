import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../db/app_database.dart';

/// `rpc('datos_campo')`: todo lo que la app guarda para trabajar sin señal
/// (perfil, asignación, equipo, plantilla, parámetros...). Se cachea entero
/// porque así se lee entero (docs/modelo-datos.md). Una sola fila: la
/// próxima vez que haya red, se reemplaza completa.
class DatosCampoRepository {
  DatosCampoRepository(this._db, this._cliente);

  final AppDatabase _db;
  final SupabaseClient _cliente;

  static const _idFila = 1;

  /// Pide `datos_campo()` al servidor y reemplaza la caché local.
  Future<Map<String, dynamic>> refrescar() async {
    final datos = await _cliente.rpc('datos_campo') as Map<String, dynamic>;
    await guardarEnCache(datos);
    return datos;
  }

  Future<void> guardarEnCache(Map<String, dynamic> datos) {
    return _db.into(_db.cacheDatosCampo).insertOnConflictUpdate(
          CacheDatosCampoCompanion.insert(
            id: const Value(_idFila),
            json: jsonEncode(datos),
            generadoEn: DateTime.now(),
          ),
        );
  }

  Future<Map<String, dynamic>?> leerCache() async {
    final fila = await (_db.select(_db.cacheDatosCampo)
          ..where((t) => t.id.equals(_idFila)))
        .getSingleOrNull();
    if (fila == null) return null;
    return jsonDecode(fila.json) as Map<String, dynamic>;
  }

  /// Al cerrar sesión: otra persona puede entrar con el mismo celular.
  Future<void> limpiarCache() => _db.delete(_db.cacheDatosCampo).go();

  /// Con red trae datos frescos; sin red, lo último que había guardado.
  /// Null solo si nunca hubo red para traer nada (primer inicio de sesión).
  Future<Map<String, dynamic>?> obtener() async {
    try {
      return await refrescar();
    } catch (_) {
      return leerCache();
    }
  }

  /// El rol del perfil en caché, para decidir la pantalla sin esperar red.
  static String? rolDe(Map<String, dynamic>? datos) {
    final perfil = datos?['perfil'];
    if (perfil is Map<String, dynamic>) return perfil['rol'] as String?;
    return null;
  }
}
