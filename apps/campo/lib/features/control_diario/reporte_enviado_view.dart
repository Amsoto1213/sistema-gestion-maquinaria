import 'package:flutter/material.dart';

import '../../core/cola/cola_salida_repository.dart';
import '../correccion/dialogo_correccion.dart';
import 'control_diario_form.dart';
import 'reporte_diario_repository.dart';

/// El reporte del día en solo lectura, en lugar del formulario (HU-11:
/// "enviado el del día, la app muestra el reporte").
class ReporteEnviadoView extends StatelessWidget {
  const ReporteEnviadoView({
    required this.reporte,
    required this.etiquetaLectura,
    this.onReintentar,
    this.onPedirCorreccion,
    super.key,
  });

  final ReporteDeHoy reporte;
  final String etiquetaLectura;
  final VoidCallback? onReintentar;

  /// HU-12: pide la corrección con una nota. Devuelve null si se pudo, o el
  /// problema en palabras.
  final Future<String?> Function(String nota)? onPedirCorreccion;

  bool get _puedePedir =>
      onPedirCorreccion != null &&
      reporte.enviado &&
      !reporte.fallido &&
      reporte.clientId != null &&
      !reporte.correccionPedida;

  String get _estado {
    if (reporte.fallido) {
      return reporte.administradoraAvisada
          ? 'No se pudo enviar. La administradora ya fue avisada.'
          : 'No se pudo enviar. Avise a la administradora.';
    }
    if (!reporte.enviado && reporte.rechazos > 0) {
      // Rechazo del servidor, no falta de señal: lo reintenta la tarea
      // periódica de Android (~15 min, puede tardar más con ahorro de batería).
      return 'No se pudo enviar. Se volverá a intentar en unos 15 minutos '
          '(intento ${reporte.rechazos} de ${ColaSalidaRepository.maxIntentos}).';
    }
    if (!reporte.enviado) return 'Guardado en el celular. Se enviará cuando haya señal.';
    if (reporte.correccionPedida) return 'Pidió corrección. La administradora lo va a revisar.';
    if (reporte.firmado) return 'Enviado y firmado por la obra.';
    if (reporte.aRevisar) return 'Enviado. La administradora lo va a revisar.';
    return 'Enviado. Falta la firma de la obra.';
  }

  @override
  Widget build(BuildContext context) {
    final novedades = reporte.novedades
        .map((v) => NovedadDiaria.desdeValor(v)?.etiqueta ?? v)
        .toList();
    if (reporte.novedadOtro != null) {
      novedades.removeWhere((n) => n == NovedadDiaria.otro.etiqueta);
      novedades.add('Otro: ${reporte.novedadOtro}');
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: reporte.fallido
              ? Colors.red.shade50
              : reporte.enviado
                  ? Colors.green.shade50
                  : Colors.amber.shade50,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              _estado,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        if (reporte.fallido) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: onReintentar,
              child: const Text('Reintentar', style: TextStyle(fontSize: 18)),
            ),
          ),
        ],
        const SizedBox(height: 12),
        _Dato(
          etiqueta: etiquetaLectura,
          valor: reporte.lecturaFinal == null ? '-' : formatoLectura(reporte.lecturaFinal!),
        ),
        _Dato(etiqueta: 'Standby', valor: reporte.huboStandby ? 'Sí' : 'No'),
        _Dato(
          etiqueta: 'Novedades',
          valor: novedades.isEmpty ? 'Ninguna' : novedades.join(', '),
        ),
        if (reporte.observaciones != null)
          _Dato(etiqueta: 'Observaciones', valor: reporte.observaciones!),
        if (_puedePedir) ...[
          const SizedBox(height: 16),
          SizedBox(
            height: 52,
            child: OutlinedButton(
              onPressed: () => abrirDialogoCorreccion(context, onPedirCorreccion!),
              child: const Text('Pedir corrección', style: TextStyle(fontSize: 18)),
            ),
          ),
        ],
      ],
    );
  }
}

class _Dato extends StatelessWidget {
  const _Dato({required this.etiqueta, required this.valor});

  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(etiqueta, style: const TextStyle(fontSize: 14, color: Colors.black54)),
          Text(valor, style: const TextStyle(fontSize: 20)),
        ],
      ),
    );
  }
}
