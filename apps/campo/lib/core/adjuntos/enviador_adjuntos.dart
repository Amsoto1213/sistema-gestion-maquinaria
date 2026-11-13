import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../cola/clasificar_error.dart';
import '../cola/enviador_cola.dart' show renovarSesionSiVencio;
import '../db/app_database.dart';
import 'adjuntos_repository.dart';

/// Sube un archivo a la Edge Function `subir-adjunto`. Lanza si el servidor
/// no confirmó que lo guardó.
typedef SubirArchivo = Future<void> Function(AdjuntosPendiente adjunto, Uint8List bytes);

/// Lee el archivo del celular. Inyectable para las pruebas.
typedef LeerArchivo = Future<Uint8List?> Function(String ruta);

class ResultadoAdjuntos {
  const ResultadoAdjuntos({this.subidos = 0, this.porReintentar = 0});

  final int subidos;

  /// Quedaron por falta de señal o de sesión.
  final int porReintentar;
}

/// Vacía la cola de adjuntos (HU-19) hacia `subir-adjunto` (HU-27). Corre
/// después de la cola de reportes: un adjunto solo sube cuando su reporte ya
/// llegó, y el archivo se borra del celular solo con la respuesta del servidor.
class EnviadorAdjuntos {
  EnviadorAdjuntos(this._repo, this._subir, {LeerArchivo? leer, DateTime Function()? ahora})
      : _leer = leer ?? _leerDeDisco,
        _ahora = ahora ?? DateTime.now;

  factory EnviadorAdjuntos.supabase(AdjuntosRepository repo, SupabaseClient cliente) {
    return EnviadorAdjuntos(repo, (a, bytes) async {
      await renovarSesionSiVencio(cliente);
      final respuesta = await cliente.functions
          .invoke(
            'subir-adjunto',
            body: {
              'entidad': a.entidad,
              'entidad_client_id': a.entidadClientId,
              'categoria': a.categoria,
              'orden': '${a.orden}',
            },
            files: [
              http.MultipartFile.fromBytes(
                'archivo',
                bytes,
                filename: a.ruta.split(Platform.pathSeparator).last,
                contentType: MediaType.parse(a.mime),
              ),
            ],
          )
          // Una foto por una red lenta tarda más que un reporte.
          .timeout(const Duration(seconds: 60));
      final datos = respuesta.data;
      if (datos is! Map || datos['id'] == null) {
        throw StateError('El servidor no confirmó el adjunto');
      }
    });
  }

  final AdjuntosRepository _repo;
  final SubirArchivo _subir;
  final LeerArchivo _leer;
  final DateTime Function() _ahora;

  static Future<Uint8List?> _leerDeDisco(String ruta) async {
    final f = File(ruta);
    if (!await f.exists()) return null;
    return f.readAsBytes();
  }

  Future<ResultadoAdjuntos> vaciar() async {
    var subidos = 0;
    var porReintentar = 0;
    final listos = await _repo.listosParaSubir();
    for (var i = 0; i < listos.length; i++) {
      final a = listos[i];
      if (!await _repo.reclamar(a.id, _ahora())) continue;
      final bytes = await _leer(a.ruta);
      if (bytes == null) {
        // El archivo ya no está (borrado a mano, limpieza del sistema): no
        // hay nada que subir. Queda como fallido para que se vea, no se reintenta.
        await _repo.rendir(a.id, 'El archivo ya no está en el celular');
        continue;
      }
      try {
        await _subir(a, bytes);
        await _repo.confirmar(a);
        subidos++;
      } catch (e) {
        final tipo = clasificarError(e);
        await _repo.marcarError(a.id, e.toString(), cuentaIntento: tipo.cuentaIntento);
        if (tipo.detieneLaCola) {
          porReintentar += listos.length - i;
          break;
        }
      }
    }
    return ResultadoAdjuntos(subidos: subidos, porReintentar: porReintentar);
  }
}
