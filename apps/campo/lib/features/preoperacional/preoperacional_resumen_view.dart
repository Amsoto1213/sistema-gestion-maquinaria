import 'package:flutter/material.dart';

import 'concepto.dart';
import 'preoperacional_repository.dart';

/// Color del concepto, el mismo en la barra del formulario y en el resumen.
Color colorConcepto(Concepto c) => switch (c) {
      Concepto.apto => Colors.green.shade700,
      Concepto.restringido => Colors.orange.shade800,
      Concepto.noApto => Colors.red.shade700,
      Concepto.incompleto => Colors.grey.shade600,
    };

class ConceptoChip extends StatelessWidget {
  const ConceptoChip({super.key, required this.concepto});

  final Concepto concepto;

  @override
  Widget build(BuildContext context) {
    return Chip(
      label: Text(concepto.etiqueta,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      backgroundColor: colorConcepto(concepto),
    );
  }
}

/// Qué debe hacer el operador según el concepto (HU-08 y HU-09).
String instruccionConcepto(Concepto c) => switch (c) {
      Concepto.apto => 'Puede operar el equipo.',
      Concepto.restringido =>
        'Opere solo con autorización de la administradora. Si no hay señal, llámela.',
      Concepto.noApto => 'NO opere este equipo. Avise a la administradora.',
      Concepto.incompleto => 'Faltan ítems por calificar.',
    };

/// Qué debe hacer el operador con el preoperacional de hoy: si la
/// administradora liberó el NO APTO o dio el Vo.Bo. al RESTR., ya puede operar.
String instruccionPreop(PreoperacionalDeHoy p) => switch (p.concepto) {
      Concepto.noApto when p.liberado => 'La administradora liberó el equipo. Puede operar.',
      Concepto.restringido when p.conVobo => 'La administradora lo autorizó. Puede operar con cuidado.',
      _ => instruccionConcepto(p.concepto),
    };

/// Texto del estado de envío, en frases cortas.
String estadoEnvioPreop(PreoperacionalDeHoy p) {
  if (p.fallido) return 'No se pudo enviar. Avise a la administradora.';
  if (!p.enviado) {
    return p.rechazos > 0
        ? 'No se pudo enviar. Se volverá a intentar en unos 15 minutos.'
        : 'Guardado en el celular. Se enviará cuando haya señal.';
  }
  if (p.conVobo) return 'Enviado. Con Vo.Bo. de la administradora.';
  if (p.aRevisar) return 'Enviado. La administradora lo va a revisar.';
  // Solo el RESTR. espera el Vo.Bo.: es la autorización para operar.
  return p.concepto == Concepto.restringido ? 'Enviado. Pendiente de Vo.Bo.' : 'Enviado.';
}

/// El preoperacional de hoy ya hecho: concepto, qué hacer, ítems en M y
/// estado de envío. Uno por equipo y día: no se vuelve a llenar.
class PreoperacionalResumenView extends StatelessWidget {
  const PreoperacionalResumenView({
    super.key,
    required this.preop,
    this.alSeguir,
    this.textoSeguir,
    this.onReintentar,
  });

  final PreoperacionalDeHoy preop;

  /// Botón "Reintentar" cuando el servidor lo rechazó 5 veces.
  final VoidCallback? onReintentar;
  final VoidCallback? alSeguir;
  final String? textoSeguir;

  @override
  Widget build(BuildContext context) {
    final liberado = preop.concepto == Concepto.noApto && preop.liberado;
    final color = liberado ? colorConcepto(Concepto.apto) : colorConcepto(preop.concepto);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
          child: Column(
            children: [
              Text(
                liberado ? 'LIBERADO' : preop.concepto.etiqueta,
                style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                instruccionPreop(preop),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 18),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Icon(preop.enviado ? Icons.cloud_done : Icons.cloud_upload_outlined,
                color: preop.fallido ? Colors.red : Colors.black54),
            const SizedBox(width: 8),
            Expanded(child: Text(estadoEnvioPreop(preop), style: const TextStyle(fontSize: 16))),
          ],
        ),
        if (preop.fallido && onReintentar != null)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: onReintentar,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ),
        if (preop.itemsMalos.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('Ítems en M', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          for (final i in preop.itemsMalos)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.warning, color: i.critico ? Colors.red : Colors.orange),
              title: Text('${i.numero}. ${i.texto}'),
              subtitle: i.observacion == null ? null : Text(i.observacion!),
            ),
        ],
        if (alSeguir != null) ...[
          const SizedBox(height: 24),
          SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: alSeguir,
              child: Text(textoSeguir ?? 'Seguir', style: const TextStyle(fontSize: 18)),
            ),
          ),
        ],
      ],
    );
  }
}
