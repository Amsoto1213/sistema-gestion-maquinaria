/// Ítems que la administradora agrega a un formulario (HU-33). Llegan en
/// `datos_campo` y quedan en el caché: se llenan con o sin señal.
enum TipoCampo { siNo, lista, numero, texto }

class CampoFormulario {
  const CampoFormulario({
    required this.id,
    required this.etiqueta,
    required this.tipo,
    this.opciones = const [],
    this.obligatorio = false,
  });

  final String id;
  final String etiqueta;
  final TipoCampo tipo;
  final List<String> opciones;
  final bool obligatorio;

  static const controlDiario = 'control_diario';
  static const tanqueo = 'tanqueo';
  static const viaje = 'viaje';

  static const _tipos = {
    'si_no': TipoCampo.siNo,
    'lista': TipoCampo.lista,
    'numero': TipoCampo.numero,
    'texto': TipoCampo.texto,
  };

  /// Los ítems de [formulario] que aplican a la máquina, en su orden: los de
  /// todas, los de su tipo y los de ella sola ([equipoId]). Sin la clave
  /// (servidor o caché viejo) o con un tipo desconocido, no se piden.
  static List<CampoFormulario> de(
    Map<String, dynamic>? datos,
    String formulario,
    String? tipoEquipo, {
    required String? equipoId,
  }) {
    final lista = datos?['campos_formulario'];
    if (lista is! List) return const [];
    List<String> textos(Object? v) => [if (v is List) for (final x in v) if (x is String) x];
    bool aplica(Map<String, dynamic> c) {
      final tipos = textos(c['tipos_equipo']), equipos = textos(c['equipos']);
      return (tipos.isEmpty && equipos.isEmpty) || tipos.contains(tipoEquipo) || equipos.contains(equipoId);
    }

    return [
      for (final c in lista)
        if (c is Map<String, dynamic> &&
            c['formulario'] == formulario &&
            c['id'] is String &&
            c['etiqueta'] is String &&
            _tipos[c['tipo']] != null &&
            aplica(c))
          CampoFormulario(
            id: c['id'] as String,
            etiqueta: c['etiqueta'] as String,
            tipo: _tipos[c['tipo']]!,
            opciones: textos(c['opciones']),
            obligatorio: c['obligatorio'] == true,
          ),
    ];
  }
}

/// Lo que la persona va respondiendo. Los números se guardan como los escribe
/// y se convierten al leer.
class RespuestasExtra {
  RespuestasExtra([Map<String, Object> iniciales = const {}]) : _valores = {...iniciales};

  final Map<String, Object> _valores;
  String? _avisado;

  Object? operator [](String id) => _valores[id];

  void poner(String id, Object? valor) {
    if (valor == null || (valor is String && valor.trim().isEmpty)) {
      _valores.remove(id);
    } else {
      _valores[id] = valor;
    }
  }

  /// Texto para volver a mostrar una respuesta escrita ("12,5").
  String texto(String id) {
    final v = _valores[id];
    if (v is num) return v.toString().replaceFirst(RegExp(r'\.0$'), '').replaceAll('.', ',');
    return v is String ? v : '';
  }

  /// Respuestas listas para enviar, por id de ítem. Conserva lo que venga de
  /// un borrador aunque el ítem ya no esté en el formulario.
  Map<String, Object> leer(List<CampoFormulario> campos) {
    final numericos = {for (final c in campos) if (c.tipo == TipoCampo.numero) c.id};
    return {
      for (final MapEntry(:key, :value) in _valores.entries)
        if (value is! String)
          key: value
        else if (!numericos.contains(key))
          key: value.trim()
        else
          key: ?_numero(value),
    };
  }

  /// El problema que hay que mostrar antes de enviar, o null si puede salir.
  /// Un número mal escrito se corrige; un ítem obligatorio vacío solo se avisa
  /// una vez: al tocar de nuevo, el reporte sale sin él (regla 3).
  String? revisar(List<CampoFormulario> campos) {
    for (final c in campos) {
      final v = _valores[c.id];
      if (c.tipo == TipoCampo.numero && v is String && _numero(v) == null) {
        return 'Revise ${c.etiqueta}: solo números.';
      }
    }
    final faltan = [for (final c in campos) if (c.obligatorio && _valores[c.id] == null) c.etiqueta];
    if (faltan.isEmpty) return null;
    final clave = faltan.join('|');
    if (_avisado == clave) return null;
    _avisado = clave;
    final cuales = faltan.length == 1 ? faltan.first : '${faltan.first} y ${faltan.length - 1} más';
    return 'Falta: $cuales. Si no lo tiene, toque otra vez.';
  }

  static double? _numero(String texto) {
    final n = double.tryParse(texto.trim().replaceAll(',', '.'));
    return n != null && n.isFinite ? n : null;
  }
}
