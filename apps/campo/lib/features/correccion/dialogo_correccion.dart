import 'package:flutter/material.dart';

/// Pide la corrección con una nota. Devuelve null si se pudo, o el problema en
/// palabras.
typedef PedirCorreccion = Future<String?> Function(String nota);

/// Pregunta qué hay que corregir y lo envía. Devuelve true si el pedido llegó.
Future<bool> abrirDialogoCorreccion(
  BuildContext context,
  PedirCorreccion enviar, {
  String ejemplo = 'la lectura final era 1023',
}) async {
  final mensaje = await showDialog<String>(
    context: context,
    builder: (_) => _DialogoCorreccion(enviar: enviar, ejemplo: ejemplo),
  );
  if (mensaje != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensaje)));
  }
  return mensaje != null;
}

/// Nota de qué hay que corregir. Se cierra solo cuando el pedido llegó.
class _DialogoCorreccion extends StatefulWidget {
  const _DialogoCorreccion({required this.enviar, required this.ejemplo});

  final PedirCorreccion enviar;
  final String ejemplo;

  @override
  State<_DialogoCorreccion> createState() => _DialogoCorreccionState();
}

class _DialogoCorreccionState extends State<_DialogoCorreccion> {
  final _nota = TextEditingController();
  String? _error;
  bool _enviando = false;

  @override
  void dispose() {
    _nota.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    setState(() {
      _enviando = true;
      _error = null;
    });
    final error = await widget.enviar(_nota.text);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop('Pedido enviado. La administradora lo va a revisar.');
    } else {
      setState(() {
        _enviando = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Pedir corrección'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Escriba qué está mal. La administradora lo corrige.', style: TextStyle(fontSize: 16)),
          const SizedBox(height: 8),
          TextField(
            controller: _nota,
            maxLength: 300,
            maxLines: 3,
            style: const TextStyle(fontSize: 18),
            decoration: InputDecoration(
              hintText: 'Ej.: ${widget.ejemplo}',
              errorText: _error,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _enviando ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar', style: TextStyle(fontSize: 16)),
        ),
        FilledButton(
          onPressed: _enviando ? null : _enviar,
          child: Text(_enviando ? 'Enviando…' : 'Enviar pedido', style: const TextStyle(fontSize: 16)),
        ),
      ],
    );
  }
}
