import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'mi_reporte.dart';
import 'mis_reportes_repository.dart';

/// Las firmas de un reporte: la imagen de las que están y cuáles faltan.
class FirmasDelReporte extends StatelessWidget {
  const FirmasDelReporte({super.key, required this.firmas});

  final List<FirmaReporte> firmas;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final f in firmas)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              key: Key('firma-${f.orden}'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(f.titulo, style: const TextStyle(fontSize: 14, color: Colors.black54)),
                if (f.nombre != null) Text(f.nombre!, style: const TextStyle(fontSize: 20)),
                if (f.firmado)
                  Container(
                    height: 120,
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.all(8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: Colors.black26),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: _Imagen(f),
                  )
                else
                  Text('Sin firma', style: TextStyle(fontSize: 20, color: Colors.orange.shade900)),
              ],
            ),
          ),
      ],
    );
  }
}

class _Imagen extends ConsumerWidget {
  const _Imagen(this.firma);

  final FirmaReporte firma;

  static Widget _aviso(String texto) =>
      Text(texto, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, color: Colors.black54));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = firma.adjuntoId;
    Widget delServidor() {
      if (id == null) return _aviso('Firmado. La imagen aún no ha llegado.');
      return switch (ref.watch(urlFirmaProvider(id))) {
        AsyncData(:final value) => Image.network(
            value,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => _aviso('Firmado. Conéctese para ver la firma.'),
          ),
        AsyncError() => _aviso('Firmado. Conéctese para ver la firma.'),
        _ => const CircularProgressIndicator(),
      };
    }

    final ruta = firma.ruta;
    if (ruta == null) return delServidor();
    // Puede haber subido, y borrarse de aquí, con la pantalla abierta.
    return Image.file(
      File(ruta),
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => id == null ? _aviso('Firmado.') : _aviso('Firmado. Vuelva a abrir el reporte para ver la firma.'),
    );
  }
}
