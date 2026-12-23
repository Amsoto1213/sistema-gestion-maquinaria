import 'package:flutter/widgets.dart';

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
  final _claves = <String, GlobalKey>{};
  bool _revisado = false;

  /// Ubica el ítem en la pantalla, para poder llevar hasta él.
  GlobalKey clave(String id) => _claves.putIfAbsent(id, GlobalKey.new);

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
  /// Un obligatorio vacío no deja enviar (decisión de H&N, 22-dic-2026). Solo
  /// frena el celular: el servidor recibe lo que llegue de una app anterior.
  String? revisar(List<CampoFormulario> campos) {
    _revisado = true;
    for (final c in campos) {
      if (_malEscrito(c)) return 'Revise ${c.etiqueta}: solo números.';
      if (_falta(c)) return 'Falta responder: ${c.etiqueta}.';
    }
    return null;
  }

  /// El aviso que va debajo del ítem, solo después de intentar enviar.
  String? aviso(CampoFormulario c) => !_revisado
      ? null
      : _malEscrito(c)
          ? 'Solo números'
          : _falta(c)
              ? 'Falta responder'
              : null;

  /// Lleva la pantalla al primer ítem con problema. No hace nada si no hay.
  void llevarAlPendiente(List<CampoFormulario> campos) {
    for (final c in campos) {
      if (!_malEscrito(c) && !_falta(c)) continue;
      final lugar = _claves[c.id]?.currentContext;
      if (lugar != null) {
        Scrollable.ensureVisible(lugar, alignment: 0.2, duration: const Duration(milliseconds: 300));
      }
      return;
    }
  }

  bool _falta(CampoFormulario c) => c.obligatorio && _valores[c.id] == null;

  bool _malEscrito(CampoFormulario c) {
    final v = _valores[c.id];
    return c.tipo == TipoCampo.numero && v is String && _numero(v) == null;
  }

  static double? _numero(String texto) {
    final n = double.tryParse(texto.trim().replaceAll(',', '.'));
    return n != null && n.isFinite ? n : null;
  }
}
