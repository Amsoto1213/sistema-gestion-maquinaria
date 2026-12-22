import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Trazos de una firma, en coordenadas del recuadro.
class ControladorFirma extends ChangeNotifier {
  final List<List<Offset>> _trazos = [];

  List<List<Offset>> get trazos => List.unmodifiable(_trazos);
  bool get vacia => _trazos.every((t) => t.isEmpty);

  void empezar(Offset p) {
    _trazos.add([p]);
    notifyListeners();
  }

  void seguir(Offset p) {
    if (_trazos.isEmpty) return;
    _trazos.last.add(p);
    notifyListeners();
  }

  void borrar() {
    _trazos.clear();
    notifyListeners();
  }

  /// PNG con fondo transparente del tamaño del recuadro, o null si está vacía.
  Future<Uint8List?> aPng(Size tamano, {double escala = 2}) async {
    if (vacia) return null;
    final grabadora = ui.PictureRecorder();
    final lienzo = Canvas(grabadora)..scale(escala);
    _PintorFirma(_trazos).paint(lienzo, tamano);
    final imagen = await grabadora
        .endRecording()
        .toImage((tamano.width * escala).round(), (tamano.height * escala).round());
    final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
    return datos?.buffer.asUint8List();
  }
}

/// Recuadro para firmar con el dedo.
class PadFirma extends StatelessWidget {
  const PadFirma({super.key, required this.controlador, this.alto = 180});

  final ControladorFirma controlador;
  final double alto;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: alto,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.black38, width: 2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: GestureDetector(
          // Va en un diálogo sin desplazamiento (ver pedirFirma): el gesto es solo del trazo.
          onPanStart: (d) => controlador.empezar(d.localPosition),
          onPanUpdate: (d) => controlador.seguir(d.localPosition),
          onTapDown: (d) {
            controlador.empezar(d.localPosition);
            controlador.seguir(d.localPosition + const Offset(0.5, 0.5));
          },
          child: ListenableBuilder(
            listenable: controlador,
            builder: (context, _) => CustomPaint(
              painter: _PintorFirma(controlador.trazos),
              size: Size.infinite,
            ),
          ),
        ),
      ),
    );
  }
}

class _PintorFirma extends CustomPainter {
  _PintorFirma(this.trazos);

  final List<List<Offset>> trazos;

  @override
  void paint(Canvas canvas, Size size) {
    final pincel = Paint()
      ..color = const Color(0xFF0F172A)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final t in trazos) {
      if (t.isEmpty) continue;
      final camino = Path()..moveTo(t.first.dx, t.first.dy);
      for (final p in t.skip(1)) {
        camino.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(camino, pincel);
    }
  }

  @override
  bool shouldRepaint(_PintorFirma old) => true;
}

/// Pantalla completa para firmar. Devuelve el PNG, o null si canceló.
Future<Uint8List?> pedirFirma(BuildContext context, {required String titulo}) {
  return Navigator.of(context).push<Uint8List>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => _PantallaFirma(titulo: titulo),
  ));
}

class _PantallaFirma extends StatefulWidget {
  const _PantallaFirma({required this.titulo});

  final String titulo;

  @override
  State<_PantallaFirma> createState() => _PantallaFirmaState();
}

class _PantallaFirmaState extends State<_PantallaFirma> {
  final _controlador = ControladorFirma();
  final _clave = GlobalKey();
  bool _faltaTrazo = false;

  @override
  void dispose() {
    _controlador.dispose();
    super.dispose();
  }

  Future<void> _listo() async {
    if (_controlador.vacia) {
      setState(() => _faltaTrazo = true);
      return;
    }
    final caja = _clave.currentContext?.findRenderObject() as RenderBox?;
    if (caja == null) return;
    final png = await _controlador.aPng(caja.size);
    if (!mounted || png == null) return;
    Navigator.of(context).pop(png);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.titulo)),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Firme con el dedo dentro del recuadro.', style: TextStyle(fontSize: 18)),
              const SizedBox(height: 12),
              PadFirma(key: _clave, controlador: _controlador, alto: 220),
              SizedBox(
                height: 28,
                child: ListenableBuilder(
                  listenable: _controlador,
                  builder: (context, _) => Text(
                    _faltaTrazo && _controlador.vacia ? 'Primero firme en el recuadro.' : '',
                    style: const TextStyle(color: Colors.red, fontSize: 16),
                  ),
                ),
              ),
              ListenableBuilder(
                listenable: _controlador,
                builder: (context, _) => Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 52,
                        child: OutlinedButton(
                          onPressed: _controlador.vacia ? null : _controlador.borrar,
                          child: const Text('Borrar', style: TextStyle(fontSize: 18)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 52,
                        child: FilledButton(
                          onPressed: _listo,
                          child: const Text('Listo', style: TextStyle(fontSize: 18)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
