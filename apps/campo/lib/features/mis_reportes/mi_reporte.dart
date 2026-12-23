import '../control_diario/control_diario_form.dart';
import '../preoperacional/concepto.dart';
import '../tanqueos/tanqueo_repository.dart' show formatoGalones, formatoPesos;
import '../viajes/inicio_conductor_page.dart' show formatoM3;

/// Los cuatro reportes de campo, con el nombre que les da el servidor y el que
/// tienen en la cola del celular.
enum TipoReporte {
  controlDiario('control_diario', 'reporte_diario', 'Control diario', 'la lectura final era 1023'),
  preoperacional('preoperacional', 'preoperacional', 'Preoperacional', 'la lectura inicial era 1015'),
  viaje('viaje', 'viaje_material', 'Viaje', 'eran 7 m³, no 14'),
  tanqueo('tanqueo', 'tanqueo', 'Tanqueo', 'fueron 20 galones, no 200');

  const TipoReporte(this.valor, this.enCola, this.etiqueta, this.ejemplo);

  final String valor;
  final String enCola;
  final String etiqueta;

  /// Para el recuadro de "Pedir corrección".
  final String ejemplo;

  static TipoReporte? desdeValor(Object? v) => values.where((t) => t.valor == v).firstOrNull;
  static TipoReporte? deLaCola(String v) => values.where((t) => t.enCola == v).firstOrNull;
}

enum EstadoMiReporte { sinEnviar, enviado, aRevisar, correccionPedida, anulado }

/// Un reporte propio (HU-40), de cualquier tipo y día.
class MiReporte {
  const MiReporte({
    required this.tipo,
    required this.clientId,
    required this.fecha,
    required this.estado,
    required this.datos,
    this.equipo,
    this.obra,
    this.recibo,
    this.nota,
  });

  final TipoReporte tipo;
  final String clientId;

  /// `yyyy-MM-dd`.
  final String fecha;
  final EstadoMiReporte estado;

  /// Los datos propios de cada tipo, como llegan de `mis_reportes`.
  final Map<String, dynamic> datos;
  final String? equipo;
  final String? obra;
  final String? recibo;

  /// Lo que pidió corregir.
  final String? nota;

  /// Null si el servidor mandó un tipo que esta versión no conoce.
  static MiReporte? desde(Map<String, dynamic> x) {
    final tipo = TipoReporte.desdeValor(x['tipo']);
    if (tipo == null || x['client_id'] is! String || x['fecha'] is! String) return null;
    final nota = x['nota_correccion'] as String?;
    return MiReporte(
      tipo: tipo,
      clientId: x['client_id'] as String,
      fecha: x['fecha'] as String,
      equipo: x['equipo'] as String? ?? (tipo == TipoReporte.tanqueo ? 'Bodega' : null),
      obra: x['obra'] as String?,
      recibo: x['recibo'] as String?,
      nota: nota,
      estado: switch (x['estado']) {
        'anulado' => EstadoMiReporte.anulado,
        'a_revisar' => nota == null ? EstadoMiReporte.aRevisar : EstadoMiReporte.correccionPedida,
        _ => EstadoMiReporte.enviado,
      },
      datos: x,
    );
  }

  /// `dd/MM/yyyy`.
  String get fechaLegible => fecha.split('-').reversed.join('/');

  bool get puedePedir => estado == EstadoMiReporte.enviado || estado == EstadoMiReporte.aRevisar;

  String get textoEstado => switch (estado) {
        EstadoMiReporte.sinEnviar => 'Sin enviar. Sale cuando haya señal.',
        EstadoMiReporte.enviado => 'Enviado',
        EstadoMiReporte.aRevisar => 'La administradora lo va a revisar',
        EstadoMiReporte.correccionPedida => 'Pidió corrección',
        EstadoMiReporte.anulado => 'Anulado',
      };

  double? _numero(String k) => datos[k] is num ? (datos[k] as num).toDouble() : null;
  String? _texto(String k) => switch (datos[k]) { final String s when s.trim().isNotEmpty => s.trim(), _ => null };
  String get _unidad => datos['unidad'] == 'km' ? 'km' : 'h';

  /// Una línea para la lista: "8,5 h", "7 m³ · Arena", "20 gal".
  String get resumen => switch (tipo) {
        TipoReporte.controlDiario => _numero('trabajado') is double
            ? '${formatoLectura(_numero('trabajado')!)} $_unidad'
            : (_numero('lectura_final') is double ? 'Final ${formatoLectura(_numero('lectura_final')!)}' : ''),
        TipoReporte.preoperacional => Concepto.desdeValor(datos['concepto'] as String?)?.etiqueta ?? '',
        TipoReporte.viaje => [if (_numero('m3') case final m?) '${formatoM3(m)} m³', ?_texto('material')].join(' · '),
        TipoReporte.tanqueo => _numero('galones') is double ? '${formatoGalones(_numero('galones')!)} gal' : '',
      };

  /// Todo lo que dice el reporte, para revisarlo antes de pedir la corrección.
  List<(String, String)> get detalle {
    final km = datos['unidad'] == 'km';
    String? lectura(String k) => _numero(k) is double ? formatoLectura(_numero(k)!) : null;
    final campos = <(String, String?)>[
      ('Fecha', fechaLegible),
      ('Equipo', equipo),
      ('Obra', obra),
      ...switch (tipo) {
        TipoReporte.controlDiario => [
            ('Recibo', recibo),
            (km ? 'Kilometraje inicial' : 'Horómetro inicial', lectura('lectura_inicial')),
            (km ? 'Kilometraje final' : 'Horómetro final', lectura('lectura_final')),
            (km ? 'Km recorridos' : 'Horas trabajadas', lectura('trabajado')),
            ('Standby', datos['hubo_standby'] == true ? 'Sí' : 'No'),
            ('Observaciones', _texto('observaciones')),
            ('Quién lo hizo', datos['hecho_en_oficina'] == true ? 'La administradora, en la oficina' : null),
          ],
        TipoReporte.preoperacional => [
            ('Resultado', Concepto.desdeValor(datos['concepto'] as String?)?.etiqueta),
            ('Lectura inicial', lectura('lectura_inicial')),
          ],
        TipoReporte.viaje => [
            ('Remisión', recibo),
            ('Material', _texto('material')),
            ('m³', _numero('m3') is double ? formatoM3(_numero('m3')!) : null),
            ('Origen', _texto('origen')),
            ('Destino', _texto('destino')),
            ('Observaciones', _texto('observaciones')),
          ],
        TipoReporte.tanqueo => [
            ('Recibo', recibo),
            ('Combustible', datos['combustible'] == 'gasolina' ? 'Gasolina' : 'ACPM'),
            ('Galones', _numero('galones') is double ? formatoGalones(_numero('galones')!) : null),
            ('Precio del galón', _numero('precio_galon') is double ? '\$${formatoPesos(_numero('precio_galon')!.round())}' : null),
            ('Valor total', _numero('valor_cop') is double ? '\$${formatoPesos(_numero('valor_cop')!.round())}' : null),
            ('Lectura', lectura('lectura')),
            ('Ciudad', _texto('ciudad')),
          ],
      },
      ('Pidió corregir', nota),
    ];
    return [
      for (final (etiqueta, valor) in campos)
        if (valor != null && valor.isNotEmpty) (etiqueta, valor),
    ];
  }
}
