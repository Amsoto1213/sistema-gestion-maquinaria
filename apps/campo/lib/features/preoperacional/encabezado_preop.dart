import '../control_diario/control_diario_form.dart';

/// Un dato del encabezado del formato (equipo, operador, mantenimiento).
class DatoEncabezado {
  const DatoEncabezado(this.etiqueta, this.valor);

  final String etiqueta;
  final String valor;
}

/// Encabezado automático del FT-SST-001 v2 (HU-08), armado con lo que trajo
/// `datos_campo`. Solo muestra lo que existe: un dato vacío no se inventa.
List<DatoEncabezado> encabezadoPreop(Map<String, dynamic>? datos) {
  final perfil = datos?['perfil'];
  final asignacion = datos?['asignacion'];
  final equipo = asignacion is Map<String, dynamic> ? asignacion['equipo'] : null;
  final obra = asignacion is Map<String, dynamic> ? asignacion['obra'] : null;

  String? texto(Object? v) {
    if (v == null) return null;
    final t = v.toString().trim();
    return t.isEmpty ? null : t;
  }

  String? fecha(Object? v) {
    final t = texto(v);
    if (t == null || t.length < 10) return t;
    // yyyy-MM-dd → dd/MM/yyyy
    return '${t.substring(8, 10)}/${t.substring(5, 7)}/${t.substring(0, 4)}';
  }

  final datosLista = <DatoEncabezado>[];
  void agregar(String etiqueta, String? valor) {
    if (valor != null) datosLista.add(DatoEncabezado(etiqueta, valor));
  }

  if (obra is Map<String, dynamic>) agregar('Obra', texto(obra['nombre']));
  if (equipo is Map<String, dynamic>) {
    final marcaLinea = [equipo['marca'], equipo['linea']]
        .map(texto)
        .whereType<String>()
        .join(' ');
    agregar('Equipo', [texto(equipo['codigo']), if (marcaLinea.isNotEmpty) marcaLinea].whereType<String>().join(' · '));
    agregar('Placa', texto(equipo['placa']));
    agregar('Modelo', texto(equipo['modelo_anio']));
    agregar('Motor', texto(equipo['motor']));
    agregar('Serie', texto(equipo['serie']));
    final proximo = equipo['proximo_mant_lectura'];
    if (proximo is num) {
      agregar('Próximo mant.', '${formatoLectura(proximo.toDouble())} ${equipo['unidad'] == 'km' ? 'km' : 'h'}');
    }
    agregar('Último mant.', fecha(equipo['ultimo_mant_fecha']));
  }
  if (perfil is Map<String, dynamic>) {
    final cedula = texto(perfil['cedula']);
    agregar('Operador', [texto(perfil['nombre']), if (cedula != null) 'C.C. $cedula'].whereType<String>().join(' · '));
    final licencia = texto(perfil['licencia_numero']);
    if (licencia != null) {
      final vence = fecha(perfil['licencia_vence']);
      agregar('Licencia', vence == null ? licencia : '$licencia · vence $vence');
    }
  }
  return datosLista;
}

/// ¿El control diario exige el preoperacional del día? (`parametros`).
bool exigePreoperacional(Map<String, dynamic>? datos) {
  final parametros = datos?['parametros'];
  return parametros is Map<String, dynamic> && parametros['exigir_preoperacional'] == true;
}
