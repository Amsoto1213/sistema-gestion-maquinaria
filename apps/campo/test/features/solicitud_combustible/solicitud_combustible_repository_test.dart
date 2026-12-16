import 'dart:convert';
import 'dart:io';

import 'package:campo/core/cola/cola_salida_repository.dart';
import 'package:campo/core/cola/enviador_cola.dart';
import 'package:campo/core/datos_campo/asignacion_campo.dart';
import 'package:campo/core/db/app_database.dart';
import 'package:campo/features/solicitud_combustible/solicitud_combustible_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

const asignacion = AsignacionCampo(
  operadorId: 'vol-1',
  obraId: 'obra-1',
  obraNombre: 'Obra Prueba',
  equipoId: 'eq-vol',
  equipoCodigo: 'VOL-01',
  equipoDescripcion: 'INTERNATIONAL 7600',
  unidad: 'km',
  lecturaAnterior: 5000,
  maxHoras: 24,
);

void main() {
  late AppDatabase db;
  late ColaSalidaRepository cola;
  late bool hayRed;
  late List<(String, Map<String, dynamic>)> enviados;
  late DateTime ahora;

  SolicitudCombustibleRepository crear() {
    final enviador = EnviadorCola(cola, (tabla, payload) async {
      if (!hayRed) throw const SocketException('sin señal');
      enviados.add((tabla, payload));
    });
    return SolicitudCombustibleRepository(
      cola: cola,
      vaciarCola: () => enviador.vaciar(),
      ahora: () => ahora,
    );
  }

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    cola = ColaSalidaRepository(db);
    hayRed = true;
    enviados = [];
    ahora = DateTime.utc(2026, 12, 16, 14);
  });

  tearDown(() => db.close());

  test('con señal sale a solicitudes_combustible con su client_id', () async {
    final r = await crear().pedir(asignacion: asignacion, nota: '  en el K2+300 ');
    expect(r, EnvioSolicitud.enviada);
    expect(enviados, hasLength(1));
    final (tabla, p) = enviados.single;
    expect(tabla, 'solicitudes_combustible');
    expect(p['solicitante_id'], 'vol-1');
    expect(p['equipo_id'], 'eq-vol');
    expect(p['nota'], 'en el K2+300');
    expect(p['client_id'], isNotEmpty);
    expect(p['capturado_en'], '2026-12-16T14:00:00.000Z');
  });

  test('sin nota manda null, no texto vacío', () async {
    await crear().pedir(asignacion: asignacion, nota: '   ');
    expect(enviados.single.$2['nota'], isNull);
  });

  test('sin señal queda guardada y sale sola al volver la red, una vez', () async {
    hayRed = false;
    final repo = crear();
    expect(await repo.pedir(asignacion: asignacion), EnvioSolicitud.guardadaSinSenal);
    expect(enviados, isEmpty);
    final pendientes = await cola.pendientes();
    expect(pendientes.single.tipo, SolicitudCombustibleRepository.tipo);

    hayRed = true;
    final enviador = EnviadorCola(cola, (tabla, payload) async => enviados.add((tabla, payload)));
    await enviador.vaciar();
    await enviador.vaciar();
    expect(enviados, hasLength(1));
    expect(jsonEncode(enviados.single.$2), contains(pendientes.single.clientId));
  });

  test('avisa si ya pidió hace poco, y no después de la ventana', () async {
    final repo = crear();
    expect(await repo.ultimoPedidoReciente(), isNull);
    await repo.pedir(asignacion: asignacion);
    ahora = ahora.add(const Duration(hours: 1));
    expect((await repo.ultimoPedidoReciente())!.isAtSameMomentAs(DateTime.utc(2026, 12, 16, 14)), isTrue);
    ahora = ahora.add(SolicitudCombustibleRepository.ventanaRepetido);
    expect(await repo.ultimoPedidoReciente(), isNull);
  });
}
