import 'package:flutter/material.dart';

import 'campos_formulario.dart';

/// Los ítems configurables dentro de un formulario (HU-33). Sin ítems no
/// ocupa espacio.
class CamposExtra extends StatelessWidget {
  const CamposExtra({required this.campos, required this.respuestas, required this.onCambio, super.key});

  final List<CampoFormulario> campos;
  final RespuestasExtra respuestas;

  /// Se llama tras cada respuesta, para redibujar y quitar el aviso.
  final VoidCallback onCambio;

  void _poner(CampoFormulario c, Object? valor) {
    respuestas.poner(c.id, valor);
    onCambio();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in campos)
          Padding(
            key: respuestas.clave(c.id),
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _campo(c),
                if (respuestas.aviso(c) case final aviso?)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(aviso, style: TextStyle(fontSize: 14, color: Colors.red.shade800)),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _campo(CampoFormulario c) {
    final etiqueta = c.obligatorio ? c.etiqueta : '${c.etiqueta} (opcional)';
    final valor = respuestas[c.id];
    if (c.tipo == TipoCampo.numero || c.tipo == TipoCampo.texto) {
      final numero = c.tipo == TipoCampo.numero;
      return TextFormField(
        key: Key('item-${c.id}'),
        initialValue: respuestas.texto(c.id),
        keyboardType: numero ? const TextInputType.numberWithOptions(decimal: true) : null,
        textCapitalization: numero ? TextCapitalization.none : TextCapitalization.sentences,
        decoration: InputDecoration(labelText: etiqueta, border: const OutlineInputBorder()),
        onChanged: (t) => _poner(c, t),
      );
    }
    return Column(
      key: Key('item-${c.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(etiqueta, style: const TextStyle(fontSize: 16)),
        const SizedBox(height: 8),
        if (c.tipo == TipoCampo.siNo)
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<bool>(
              emptySelectionAllowed: true,
              segments: const [
                ButtonSegment(value: true, label: Text('Sí', style: TextStyle(fontSize: 18))),
                ButtonSegment(value: false, label: Text('No', style: TextStyle(fontSize: 18))),
              ],
              selected: {if (valor is bool) valor},
              onSelectionChanged: (s) => _poner(c, s.isEmpty ? null : s.first),
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final o in c.opciones)
                ChoiceChip(
                  label: Text(o),
                  selected: valor == o,
                  onSelected: (sel) => _poner(c, sel ? o : null),
                ),
            ],
          ),
      ],
    );
  }
}
