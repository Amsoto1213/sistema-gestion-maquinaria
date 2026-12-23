import '../items/campos_formulario.dart';

/// Lo que el encargado de combustible necesita de `datos_campo` (HU-13 y
/// HU-14). Se arma desde el JSON cacheado: funciona sin señal.
class EquipoTanqueo {
  const EquipoTanqueo({
    required this.id,
    required this.codigo,
    required this.tipo,
    required this.esMenor,
    required this.placa,
    required this.unidad,
    required this.ultimaLectura,
    required this.operadorId,
    required this.operadorNombre,
    required this.obraId,
  });

  /// Combustible que el encargado lleva a la bodega de una obra (HU-34): no es
  /// una máquina, así que no lleva horómetro ni operador.
  const EquipoTanqueo.bodega({required this.obraId})
      : id = '',
        codigo = 'Bodega',
        tipo = '',
        esMenor = true,
        placa = null,
        unidad = 'ninguna',
        ultimaLectura = null,
        operadorId = null,
        operadorNombre = null;

  bool get esBodega => id.isEmpty;

  final String id;
  final String codigo;
  final String tipo;

  /// Ranas, canguros, trompos: horómetro opcional (HU-05, HU-13).
  final bool esMenor;
  final String? placa;

  /// 'h', 'km' o 'ninguna'.
  final String unidad;
  final double? ultimaLectura;
  final String? operadorId;
  final String? operadorNombre;

  /// Obra donde está la máquina (la obra es la de la máquina).
  final String? obraId;

  bool get pideLectura => unidad != 'ninguna';

  /// Para el buscador: código o placa, sin importar mayúsculas ni guiones.
  bool coincide(String texto) {
    String n(String s) => s.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
    final q = n(texto);
    if (q.isEmpty) return true;
    return n(codigo).contains(q) || n(placa ?? '').contains(q) || n(tipo).contains(q);
  }

  static EquipoTanqueo? desde(Object? j) {
    if (j is! Map<String, dynamic> || j['id'] == null) return null;
    return EquipoTanqueo(
      id: j['id'] as String,
      codigo: j['codigo'] as String? ?? '',
      tipo: j['tipo'] as String? ?? '',
      esMenor: j['clase'] == 'menor',
      placa: j['placa'] as String?,
      unidad: j['unidad'] as String? ?? 'h',
      ultimaLectura: (j['ultima_lectura'] as num?)?.toDouble(),
      operadorId: j['operador_id'] as String?,
      operadorNombre: j['operador_nombre'] as String?,
      obraId: j['obra_id'] as String?,
    );
  }
}

/// Pedido de combustible pendiente (HU-14).
class SolicitudPendiente {
  const SolicitudPendiente({
    required this.clientId,
    required this.equipoId,
    required this.capturadoEn,
    required this.nota,
  });

  final String clientId;
  final String equipoId;
  final DateTime capturadoEn;
  final String? nota;

  static SolicitudPendiente? desde(Object? j) {
    if (j is! Map<String, dynamic>) return null;
    final cuando = DateTime.tryParse(j['capturado_en'] as String? ?? '');
    if (j['equipo_id'] == null || cuando == null) return null;
    return SolicitudPendiente(
      clientId: j['client_id'] as String? ?? '',
      equipoId: j['equipo_id'] as String,
      capturadoEn: cuando,
      nota: j['nota'] as String?,
    );
  }
}

/// Una obra activa, para escoger a cuál va el combustible de Bodega.
typedef ObraBodega = ({String id, String nombre});

class DatosCombustible {
  const DatosCombustible({
    required this.perfilId,
    required this.obraId,
    required this.obraNombre,
    required this.equipos,
    required this.solicitudes,
    this.esEncargado = false,
    this.obras = const [],
    this.obrasTanqueo = const [],
    this.equiposAutorizados = const {},
    this.datos,
  });

  final String perfilId;
  final String? obraId;

  final bool esEncargado;

  /// Obras activas; vacía para quien no es encargado.
  final List<ObraBodega> obras;

  /// Obra de su asignación; si puede tanquear en varias (HU-31), todas.
  final String obraNombre;

  /// HU-31: ids de las obras donde puede tanquear hoy (encargado: la suya;
  /// operador o conductor: las obras donde están sus máquinas autorizadas).
  final List<String> obrasTanqueo;

  /// HU-31 (por máquina desde el 21-dic): ids de las máquinas de sus permisos.
  final Set<String> equiposAutorizados;
  final List<EquipoTanqueo> equipos;

  /// Por antigüedad: la más vieja primero.
  final List<SolicitudPendiente> solicitudes;

  /// El JSON de `datos_campo`, para leer los ítems de cada máquina.
  final Map<String, dynamic>? datos;

  /// Ítems configurables que se piden al tanquear [e] (HU-33).
  List<CampoFormulario> camposDe(EquipoTanqueo e) =>
      CampoFormulario.de(datos, CampoFormulario.tanqueo, e.tipo, equipoId: e.id);

  /// Solo el encargado lleva combustible a bodega. Sale propuesta su obra; en
  /// el formulario puede escoger otra.
  EquipoTanqueo? get bodega =>
      esEncargado && (obraId != null || obras.isNotEmpty) ? EquipoTanqueo.bodega(obraId: obraId) : null;

  /// Primero los de su obra y sus máquinas autorizadas; los demás salen al buscar.
  List<EquipoTanqueo> deMiObra() {
    final mias = {...obrasTanqueo, ?obraId};
    if (obrasTanqueo.isEmpty && obraId == null) return equipos;
    return [
      for (final e in equipos)
        if (e.obraId == null || mias.contains(e.obraId) || equiposAutorizados.contains(e.id)) e,
    ];
  }

  /// HU-31: un operador o conductor que la administradora autorizó a
  /// tanquear. Al encargado no se le muestra: ya tiene su pantalla.
  static bool puedeTanquearAparte(Map<String, dynamic>? datos) {
    final perfil = datos?['perfil'];
    final obras = datos?['obras_tanqueo'];
    if (perfil is! Map<String, dynamic> || perfil['rol'] == 'combustible') return false;
    // 'tanquea' llega desde el permiso por máquina; sin él, un servidor viejo.
    final tanquea = datos?['tanquea'];
    if (tanquea is bool) return tanquea;
    return obras is List && obras.isNotEmpty;
  }

  EquipoTanqueo? equipo(String id) {
    for (final e in equipos) {
      if (e.id == id) return e;
    }
    return null;
  }

  static DatosCombustible? desde(Map<String, dynamic>? datos) {
    final perfil = datos?['perfil'];
    if (perfil is! Map<String, dynamic> || perfil['id'] == null) return null;
    final asignacion = datos!['asignacion'];
    final obra = asignacion is Map<String, dynamic> ? asignacion['obra'] : null;
    final equipos = datos['equipos'];
    final solicitudes = datos['solicitudes_pendientes'];
    final obrasJson = datos['obras_tanqueo'];
    final obras = [
      if (obrasJson is List)
        for (final o in obrasJson)
          if (o is Map<String, dynamic> && o['id'] is String) (id: o['id'] as String, nombre: o['nombre'] as String? ?? ''),
    ];
    final autorizados = datos['equipos_tanqueo'];
    final esEncargado = perfil['rol'] == 'combustible';
    final activasJson = datos['obras_bodega'];
    final activas = <ObraBodega>[
      if (activasJson is List)
        for (final o in activasJson)
          if (o is Map<String, dynamic> && o['id'] is String) (id: o['id'] as String, nombre: o['nombre'] as String? ?? ''),
    ];
    final nombreAsignacion = obra is Map<String, dynamic> ? obra['nombre'] as String? ?? '' : '';
    return DatosCombustible(
      perfilId: perfil['id'] as String,
      datos: datos,
      esEncargado: esEncargado,
      // Datos guardados antes de este cambio: solo se conoce la suya.
      obras: activas.isEmpty && esEncargado && obra is Map<String, dynamic> && obra['id'] is String
          ? [(id: obra['id'] as String, nombre: obra['nombre'] as String? ?? '')]
          : activas,
      // El operador con permiso está asignado a su máquina: sus obras para
      // tanquear son las de sus máquinas autorizadas, no la de su asignación.
      obraId: esEncargado && obra is Map<String, dynamic> ? obra['id'] as String? : null,
      obraNombre: obras.length > 1 || (!esEncargado && obras.isNotEmpty)
          ? obras.map((o) => o.nombre).join(', ')
          : nombreAsignacion,
      obrasTanqueo: [for (final o in obras) o.id],
      equiposAutorizados: {
        if (autorizados is List)
          for (final id in autorizados)
            if (id is String) id,
      },
      equipos: [
        if (equipos is List)
          for (final e in equipos) ?EquipoTanqueo.desde(e),
      ],
      solicitudes: [
        if (solicitudes is List)
          for (final s in solicitudes) ?SolicitudPendiente.desde(s),
      ]..sort((a, b) => a.capturadoEn.compareTo(b.capturadoEn)),
    );
  }
}
