import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'pad_firma.dart';

/// Tope de una foto en el celular (CLAUDE.md, regla 4).
const limiteFotoBytes = 500 * 1024;

/// Si la cámara ya la entregó pequeña, sale igual. Si no, la reduce y baja
/// la calidad hasta quedar bajo [limite]. Corre en un aislado aparte
/// ([compute]): decodificar una foto bloquea un celular de gama baja.
Uint8List ajustarFoto(Uint8List bytes, {int limite = limiteFotoBytes}) {
  if (bytes.length <= limite) return bytes;
  final original = img.decodeImage(bytes);
  if (original == null) return bytes;
  var foto = original;
  Uint8List salida = bytes;
  for (final (lado, calidad) in const [(1280, 70), (1024, 60), (960, 50), (800, 45), (640, 40)]) {
    if (foto.width > lado || foto.height > lado) {
      foto = foto.width >= foto.height
          ? img.copyResize(original, width: lado)
          : img.copyResize(original, height: lado);
    }
    salida = img.encodeJpg(foto, quality: calidad);
    if (salida.length <= limite) break;
  }
  return salida;
}

/// Carpeta de la app donde esperan las fotos y firmas hasta que el servidor
/// las confirma. No es la galería: la persona no las ve ni las borra.
Future<Directory> carpetaAdjuntos() async {
  final base = await getApplicationDocumentsDirectory();
  final dir = Directory('${base.path}${Platform.pathSeparator}adjuntos');
  if (!await dir.exists()) await dir.create(recursive: true);
  return dir;
}

Future<String> guardarEnCelular(Uint8List bytes, String extension) async {
  final dir = await carpetaAdjuntos();
  final ruta = '${dir.path}${Platform.pathSeparator}${const Uuid().v4()}.$extension';
  await File(ruta).writeAsBytes(bytes, flush: true);
  return ruta;
}

/// Abre la cámara y guarda la foto comprimida. null si la persona canceló.
/// Lanza si la cámara no abre: la pantalla ofrece seguir sin foto.
Future<String?> tomarFoto() async {
  final archivo = await ImagePicker().pickImage(
    source: ImageSource.camera,
    maxWidth: 1280,
    maxHeight: 1280,
    imageQuality: 70,
    requestFullMetadata: false,
  );
  if (archivo == null) return null;
  final bytes = await compute(ajustarFoto, await archivo.readAsBytes());
  final ruta = await guardarEnCelular(bytes, 'jpg');
  try {
    await File(archivo.path).delete(); // la copia temporal de la cámara
  } catch (_) {}
  return ruta;
}

/// Borra un archivo que la persona descartó antes de enviar.
Future<void> descartarArchivo(String? ruta) async {
  if (ruta == null) return;
  try {
    final f = File(ruta);
    if (await f.exists()) await f.delete();
  } catch (_) {}
}

/// Lo que las pantallas usan para fotos y firmas. Las pruebas lo reemplazan.
class CapturaAdjuntos {
  const CapturaAdjuntos();

  /// Ruta de la foto guardada, o null si canceló. Lanza si la cámara no abre.
  Future<String?> foto() => tomarFoto();

  /// Pide la firma en pantalla completa y la guarda. null si canceló.
  Future<String?> firma(BuildContext context, {required String titulo}) async {
    final png = await pedirFirma(context, titulo: titulo);
    if (png == null) return null;
    return guardarEnCelular(png, 'png');
  }

  Future<void> descartar(String? ruta) => descartarArchivo(ruta);
}
