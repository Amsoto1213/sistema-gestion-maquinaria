/// Plantilla del preoperacional (FT-SST-001 v2) que llega en `datos_campo`
/// con los ítems que aplican al equipo asignado. Se arma desde el JSON
/// cacheado, así el formulario funciona sin señal.
class ItemPlantilla {
  const ItemPlantilla({
    required this.id,
    required this.numero,
    required this.seccion,
    required this.seccionOrden,
    required this.texto,
    required this.critico,
  });

  final String id;
  final int numero;
  final String seccion;
  final int seccionOrden;
  final String texto;

  /// En M deja el equipo NO APTO.
  final bool critico;

  static ItemPlantilla? desde(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = json['id'];
    final numero = json['numero'];
    final texto = json['texto'];
    if (id is! String || numero is! num || texto is! String) return null;
    return ItemPlantilla(
      id: id,
      numero: numero.toInt(),
      seccion: json['seccion'] as String? ?? '',
      seccionOrden: (json['seccion_orden'] as num?)?.toInt() ?? 0,
      texto: texto,
      critico: json['critico'] == true,
    );
  }
}

class SeccionPlantilla {
  const SeccionPlantilla({required this.nombre, required this.items});

  final String nombre;
  final List<ItemPlantilla> items;
}

class PlantillaPreop {
  const PlantillaPreop({
    required this.id,
    required this.titulo,
    required this.codigoFormato,
    required this.version,
    required this.items,
  });

  final String id;
  final String titulo;
  final String codigoFormato;
  final int version;

  /// Ordenados por número, como en el formato en papel.
  final List<ItemPlantilla> items;

  /// Secciones en el orden del formato; los ítems de cada una, por número.
  List<SeccionPlantilla> get secciones {
    final porSeccion = <String, List<ItemPlantilla>>{};
    final orden = <String, int>{};
    for (final item in items) {
      porSeccion.putIfAbsent(item.seccion, () => []).add(item);
      orden.putIfAbsent(item.seccion, () => item.seccionOrden);
    }
    final nombres = porSeccion.keys.toList()
      ..sort((a, b) {
        final c = orden[a]!.compareTo(orden[b]!);
        return c != 0 ? c : porSeccion[a]!.first.numero.compareTo(porSeccion[b]!.first.numero);
      });
    return [
      for (final n in nombres)
        SeccionPlantilla(
          nombre: n,
          items: porSeccion[n]!..sort((a, b) => a.numero.compareTo(b.numero)),
        ),
    ];
  }

  /// Null si el equipo no lleva preoperacional (equipo menor, otro rol) o
  /// si no hay datos guardados.
  static PlantillaPreop? desde(Map<String, dynamic>? datos) {
    final p = datos?['plantilla'];
    if (p is! Map<String, dynamic> || p['id'] is! String) return null;
    final items = [
      for (final i in (p['items'] as List? ?? const [])) ?ItemPlantilla.desde(i),
    ]..sort((a, b) => a.numero.compareTo(b.numero));
    if (items.isEmpty) return null;
    return PlantillaPreop(
      id: p['id'] as String,
      titulo: p['titulo'] as String? ?? '',
      codigoFormato: p['codigo_formato'] as String? ?? '',
      version: (p['version'] as num?)?.toInt() ?? 1,
      items: items,
    );
  }
}
