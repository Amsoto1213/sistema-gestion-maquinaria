import 'dart:convert';

import 'package:campo/core/cola/cola_salida_repository.dart';
import 'package:campo/core/datos_campo/asignacion_campo.dart';
import 'package:campo/core/db/app_database.dart';
import 'package:campo/features/control_diario/control_diario_form.dart';
import 'package:campo/features/control_diario/reporte_diario_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

const asignacion = AsignacionCampo(
  operadorId: 'op-1',
  obraId: 'obra-1',
  obraNombre: 'Obra Prueba',
  equipoId: 'eq-1',
  equipoCodigo: 'EXC-1',
  equipoDescripcion: 'HITACHI ZX210LC-5B',
  unidad: 'h',
  lecturaAnterior: 1000,
  maxHoras: 24,
);

void main() {
  late AppDatabase db;
  late ColaSalidaRepository cola;
  late int vaciados;
  late bool hayRed;
  Map<String, dynamic>? remoto;
  // 13 oct 2026, 10:00 en Colombia
  final ahora = DateTime.utc(2026, 10, 13, 15);

  ReporteDiarioRepository crear() => ReporteDiarioRepository(
        cola: cola,
        vaciarCola: () async {
          vaciados++;
          if (!hayRed) throw Exception('sin señal');
        },
        consultarRemoto: (fecha) async {
          if (!hayRed) throw Exception('sin señal');
          return remoto;
        },
        ahora: () => ahora,
      );

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    cola = ColaSalidaRepository(db);
    vaciados = 0;
    hayRed = true;
    remoto = null;
  });

  tearDown(() => db.close());

  Future<String> enviarUno(ReporteDiarioRepository repo) => repo.enviar(
        asignacion: asignacion,
        lecturaFinal: 1008.5,
        huboStandby: true,
        novedades: {NovedadDiaria.pinchado, NovedadDiaria.otro},
        novedadOtro: '  Se soltó una manguera ',
        observaciones: '',
      );

  test('el recibo y los ítems configurables viajan solo si hay respuestas', () async {
    final repo = crear();
    final sin = await enviarUno(repo);
    final con = await repo.enviar(
      asignacion: asignacion, lecturaFinal: 1009, huboStandby: false, novedades: {}, novedadOtro: '',
      observaciones: '', recibo: ' 3094 ', datosExtra: {'i1': 'Tramo 2'},
    );
    Future<Map<String, dynamic>> payload(String id) async =>
        jsonDecode((await cola.porClientId(id))!.payload) as Map<String, dynamic>;
    expect((await payload(sin)).containsKey('datos_extra'), isFalse);
    expect((await payload(con))['datos_extra'], {'i1': 'Tramo 2'});
    expect((await payload(sin)).containsKey('recibo'), isFalse);
    expect((await payload(con))['recibo'], '3094');
  });

  test('enviar guarda en la cola con client_id y capturado_en, e intenta enviar', () async {
    final repo = crear();
    final clientId = await enviarUno(repo);

    final fila = (await cola.porClientId(clientId))!;
    expect(fila.tipo, 'reporte_diario');
    final p = jsonDecode(fila.payload) as Map<String, dynamic>;
    expect(p['client_id'], clientId);
    expect(p['capturado_en'], '2026-10-13T15:00:00.000Z');
    expect(p['fecha'], '2026-10-13');
    expect(p['lectura_final'], 1008.5);
    expect(p['hubo_standby'], true);
    expect(p['novedades'], ['otro', 'pinchado']);
    expect(p['novedad_otro'], 'Se soltó una manguera');
    expect(p['observaciones'], isNull);
    // respaldo: el servidor fija estos desde la asignación vigente
    expect(p['equipo_id'], 'eq-1');
    expect(p['obra_id'], 'obra-1');
    expect(vaciados, 1);
  });

  test('sin señal igual queda guardado y se muestra como no enviado', () async {
    hayRed = false;
    final repo = crear();
    await enviarUno(repo);

    final reporte = (await repo.reporteDeHoy())!;
    expect(reporte.enviado, isFalse);
    expect(reporte.lecturaFinal, 1008.5);
    expect(reporte.novedades, ['otro', 'pinchado']);
  });

  test('el novedad_otro solo viaja si "Otro" está marcado', () async {
    final repo = crear();
    final id = await repo.enviar(
      asignacion: asignacion,
      lecturaFinal: 1001,
      huboStandby: false,
      novedades: {NovedadDiaria.varado},
      novedadOtro: 'texto que sobra',
      observaciones: 'Todo normal',
    );
    final p = jsonDecode((await cola.porClientId(id))!.payload) as Map<String, dynamic>;
    expect(p['novedad_otro'], isNull);
    expect(p['observaciones'], 'Todo normal');
  });

  test('la actividad viaja en el reporte', () async {
    final repo = crear();
    final id = await repo.enviar(
      asignacion: asignacion,
      lecturaFinal: 1001,
      huboStandby: false,
      novedades: {},
      novedadOtro: '',
      observaciones: '',
      actividadId: 4,
      actividadOtra: '  Riego de vía ',
    );
    final p = jsonDecode((await cola.porClientId(id))!.payload) as Map<String, dynamic>;
    expect(p['actividad_id'], 4);
    expect(p['actividad_otra'], 'Riego de vía');
  });

  test('reporteDeHoy sin nada local ni remoto: null', () async {
    expect(await crear().reporteDeHoy(), isNull);
  });

  test('reporteDeHoy ignora lo capturado otro día', () async {
    await cola.encolar(
      clientId: 'ayer',
      tipo: 'reporte_diario',
      payloadJson: jsonEncode({'lectura_final': 990}),
      capturadoEn: DateTime.utc(2026, 10, 12, 15),
    );
    expect(await crear().reporteDeHoy(), isNull);
  });

  test('enviado: toma del servidor si hay red (firma y revisión)', () async {
    final repo = crear();
    final id = await enviarUno(repo);
    await cola.marcarEnviado(id);
    remoto = {
      'lectura_final': 1008.5,
      'hubo_standby': true,
      'novedades': ['pinchado'],
      'representante_firmado_en': '2026-10-13T20:00:00Z',
      'estado': 'a_revisar',
    };

    final reporte = (await repo.reporteDeHoy())!;
    expect(reporte.enviado, isTrue);
    expect(reporte.firmado, isTrue);
    expect(reporte.aRevisar, isTrue);
  });

  test('enviado sin red: usa lo local y lo da por enviado', () async {
    final repo = crear();
    final id = await enviarUno(repo);
    await cola.marcarEnviado(id);
    hayRed = false;

    final reporte = (await repo.reporteDeHoy())!;
    expect(reporte.enviado, isTrue);
    expect(reporte.firmado, isFalse);
  });

  test('reinstalación: sin cola local, lo trae del servidor', () async {
    remoto = {
      'lectura_final': 1012,
      'hubo_standby': false,
      'novedades': <String>[],
      'firmado_en': '2026-10-13T20:00:00Z', // la de la administradora ya no cuenta
      'representante_firmado_en': null,
      'estado': 'enviado',
    };
    final reporte = (await crear().reporteDeHoy())!;
    expect(reporte.enviado, isTrue);
    expect(reporte.lecturaFinal, 1012);
    expect(reporte.firmado, isFalse);
  });

  test('cuenta los detenidos de otros días, no el de hoy ni los que se reintentan', () async {
    Future<void> guardar(String id, DateTime cuando, {required int rechazos}) async {
      await cola.encolar(
        clientId: id,
        tipo: ReporteDiarioRepository.tipo,
        payloadJson: jsonEncode({'client_id': id}),
        capturadoEn: cuando,
      );
      for (var i = 0; i < rechazos; i++) {
        await cola.marcarError(id, 'rechazado');
      }
    }

    const max = ColaSalidaRepository.maxIntentos;
    await guardar('ayer', ahora.subtract(const Duration(days: 1)), rechazos: max);
    await guardar('antier', ahora.subtract(const Duration(days: 2)), rechazos: max);
    await guardar('ayer-reintentando', ahora.subtract(const Duration(days: 1)), rechazos: 2);
    await guardar('hoy', ahora, rechazos: max);

    final repo = crear();
    expect(await repo.fallidosDeOtrosDias(), 2);

    await repo.reintentarFallidos();
    expect(await repo.fallidosDeOtrosDias(), 0);
  });
}
