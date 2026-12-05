import '../control_diario/control_diario_form.dart';
import 'plantilla_preop.dart';

/// Calificación de un ítem, con el mismo valor que el enum `calificacion`
/// de la base.
enum Calificacion {
  bueno('B', 'B'),
  malo('M', 'M'),
  noAplica('NA', 'N/A');

  const Calificacion(this.valor, this.etiqueta);

  final String valor;
  final String etiqueta;

  static Calificacion? desdeValor(String? v) {
    for (final c in values) {
      if (c.valor == v) return c;
    }
    return null;
  }
}

/// Concepto del preoperacional (CLAUDE.md, regla 7). `incompleto` solo
/// existe en el celular: es un borrador que no se envía.
enum Concepto {
  apto('APTO', 'APTO'),
  restringido('RESTR', 'RESTRINGIDO'),
  noApto('NO_APTO', 'NO APTO'),
  incompleto(null, 'INCOMPLETO');

  const Concepto(this.valor, this.etiqueta);

  /// Valor del enum `concepto_preop` de la base (null en [incompleto]).
  final String? valor;
  final String etiqueta;

  static Concepto? desdeValor(String? v) {
    for (final c in values) {
      if (c.valor != null && c.valor == v) return c;
    }
    return null;
  }
}

/// Mismo cálculo que `enviar_preoperacional` en el servidor: NO APTO si hay
/// un crítico en M, RESTR. si hay otro M, APTO si no. Se calcula en el
/// celular para bloquear el equipo aunque no haya señal; el servidor tiene
/// la última palabra.
Concepto calcularConcepto(
  List<ItemPlantilla> items,
  Map<String, Calificacion> calificaciones,
) {
  if (items.any((i) => !calificaciones.containsKey(i.id))) {
    return Concepto.incompleto;
  }
  final malos = items.where((i) => calificaciones[i.id] == Calificacion.malo);
  if (malos.any((i) => i.critico)) return Concepto.noApto;
  if (malos.isNotEmpty) return Concepto.restringido;
  return Concepto.apto;
}

/// Por qué no se puede enviar todavía, o null si está listo.
String? faltaParaEnviar({
  required List<ItemPlantilla> items,
  required Map<String, Calificacion> calificaciones,
  required Map<String, String> observaciones,
  required String lecturaTexto,
  required bool pideLectura,
  Set<String>? itemsConFoto,
  bool? firmado,
}) {
  if (pideLectura && leerLectura(lecturaTexto) == null) {
    return lecturaTexto.trim().isEmpty
        ? 'Escriba la lectura de inicio.'
        : 'Use solo números y un decimal. Ejemplo: 1250,5';
  }
  final sinCalificar = items.where((i) => !calificaciones.containsKey(i.id)).length;
  if (sinCalificar > 0) {
    return sinCalificar == 1
        ? 'Falta calificar 1 ítem.'
        : 'Faltan calificar $sinCalificar ítems.';
  }
  final sinObs = items
      .where((i) =>
          calificaciones[i.id] == Calificacion.malo &&
          (observaciones[i.id] ?? '').trim().isEmpty)
      .map((i) => i.numero)
      .toList();
  if (sinObs.isNotEmpty) {
    return 'Escriba qué pasa en ${sinObs.length == 1 ? 'el ítem' : 'los ítems'} '
        '${sinObs.join(', ')}.';
  }
  // HU-19: cada M lleva foto (o la nota de que la cámara no abrió).
  if (itemsConFoto != null) {
    final sinFoto = items
        .where((i) => calificaciones[i.id] == Calificacion.malo && !itemsConFoto.contains(i.id))
        .map((i) => i.numero)
        .toList();
    if (sinFoto.isNotEmpty) {
      return 'Tome la foto ${sinFoto.length == 1 ? 'del ítem' : 'de los ítems'} ${sinFoto.join(', ')}.';
    }
  }
  if (firmado == false) return 'Falta su firma.';
  return null;
}
