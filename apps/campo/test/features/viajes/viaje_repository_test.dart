import 'dart:io';

import 'package:campo/core/adjuntos/adjuntos_repository.dart';
import 'package:campo/core/cola/cola_salida_repository.dart';
import 'package:campo/core/cola/enviador_cola.dart';
import 'package:campo/core/datos_campo/asignacion_campo.dart';
import 'package:campo/core/db/app_database.dart';
import 'package:campo/features/viajes/inicio_conductor_page.dart';
import 'package:campo/features/viajes/viaje_repository.dart';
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

NuevoViaje viaje({int? material = 3, double m3 = 7.5, String? firma = '/tmp/f.png', String? conductor, List<String> fotos = const []}) =>
    NuevoViaje(
      materialId: material,
      materialOtro: material == null ? ' Recebo ' : 'no va',
      cantera: ' Turbaco ',
      m3: m3,
      horaCargue: DateTime.utc(2026, 12, 16, 13),
      horaDescargue: DateTime.utc(2026, 12, 16, 14),
      puntoCargue: 'K0+100',
      puntoDescargue: '',
      receptorNombre: ' Pedro ',
      observaciones: '',
      firma: firma,
      firmaConductor: conductor,
      fotos: fotos,
    );

void main() {
  late AppDatabase db;
  late ColaSalidaRepository cola;
  late AdjuntosRepository adjuntos;
  late bool hayRed;
  late List<(String, Map<String, dynamic>)> enviados;
  late DateTime ahora;

  ViajeRepository crear() {
    final enviador = EnviadorCola(cola, (tabla, payload) async {
      if (!hayRed) throw const SocketException('sin señal');
      enviados.add((tabla, payload));
    });
    return ViajeRepository(cola: cola, vaciarCola: enviador.vaciar, adjuntos: adjuntos, ahora: () => ahora);
  }

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    cola = ColaSalidaRepository(db);
    adjuntos = AdjuntosRepository(db);
    hayRed = true;
    enviados = [];
    ahora = DateTime.utc(2026, 12, 16, 15); // 10:00 en Colombia
  });

  tearDown(() => db.close());

  test('los ítems configurables sobreviven al borrador y viajan con el viaje', () async {
    final repo = crear();
    final extra = <String, Object>{'i1': 'Ruta 1', 'i2': true, 'i3': 2.5};
    await repo.guardarBorrador(
      viaje: NuevoViaje(
        materialId: 3, materialOtro: '', cantera: '', m3: 7, horaCargue: null, horaDescargue: null,
        puntoCargue: '', puntoDescargue: '', receptorNombre: '', observaciones: '', datosExtra: extra,
      ),
    );
    final b = (await repo.borrador())!;
    expect(b.viaje.datosExtra, extra);
    await repo.enviar(asignacion: asignacion, viaje: b.viaje, borrador: b);
    expect(enviados.single.$2['datos_extra'], extra);
  });

  test('envía solo columnas de viajes_material; la obra es la de la volqueta', () async {
    await crear().enviar(asignacion: asignacion, viaje: viaje());
    final (tabla, p) = enviados.single;
    expect(tabla, 'viajes_material');
    expect(p.keys.toSet(), {
      'client_id', 'conductor_id', 'equipo_id', 'obra_id', 'fecha', 'capturado_en', 'material_id',
      'material_otro', 'cantera', 'm3', 'hora_cargue', 'hora_descargue', 'punto_cargue',
      'punto_descargue', 'receptor_nombre', 'recibo', 'observaciones',
    });
    expect(p['obra_id'], 'obra-1');
    expect(p['fecha'], '2026-12-16');
    expect(p['material_id'], 3);
    expect(p['material_otro'], isNull);
    expect(p['cantera'], 'Turbaco');
    expect(p['punto_descargue'], isNull);
    expect(p['receptor_nombre'], 'Pedro');
    expect(p['observaciones'], isNull);
    expect(p['recibo'], isNull);
  });

  test('el número de remisión viaja limpio y sobrevive al borrador', () async {
    final v = NuevoViaje.desdeJson({...viaje().aJson(), 'recibo': ' R-2040 '});
    expect(v.recibo, ' R-2040 ');
    await crear().enviar(asignacion: asignacion, viaje: v);
    expect(enviados.single.$2['recibo'], 'R-2040');
  });

  test('canterasDe lee la lista y descarta lo que no es texto', () {
    expect(canterasDe({'canteras': ['Obra', ' Cimaco ', 3, '']}), ['Obra', 'Cimaco']);
    expect(canterasDe({}), isEmpty);
    expect(canterasDe(null), isEmpty);
  });

  test('material Otro va en texto y sin firma queda anotado', () async {
    await crear().enviar(asignacion: asignacion, viaje: viaje(material: null, firma: null));
    final p = enviados.single.$2;
    expect(p['material_id'], isNull);
    expect(p['material_otro'], 'Recebo');
    expect(p['observaciones'], ViajeRepository.notaSinFirma);
  });

  test('registra la firma y hasta 4 fotos como adjuntos del viaje', () async {
    final id = await crear().enviar(
      asignacion: asignacion,
      viaje: viaje(fotos: ['/a.jpg', '/b.jpg', '/c.jpg', '/d.jpg', '/e.jpg']),
    );
    final filas = await db.select(db.adjuntosPendientes).get();
    expect(filas.where((f) => f.categoria == 'firma'), hasLength(1));
    expect(filas.where((f) => f.categoria == 'foto').map((f) => f.orden), [1, 2, 3, 4]);
    expect(filas.every((f) => f.entidad == 'viaje_material' && f.entidadClientId == id), isTrue);
  });

  test('sin señal queda en la cola, cuenta en el día y sale una vez', () async {
    hayRed = false;
    final repo = crear();
    await repo.enviar(asignacion: asignacion, viaje: viaje(m3: 7.5));
    await repo.enviar(asignacion: asignacion, viaje: viaje(m3: 6));
    var hoy = await repo.deHoy(materiales: const [Opcion(3, 'Zahorra')]);
    expect(hoy.map((v) => v.enviado), [false, false]);
    expect(hoy.first.material, 'Zahorra');
    final total = totalDelDia(hoy);
    expect(total.viajes, 2);
    expect(total.m3, 13.5);

    hayRed = true;
    await repo.intentarEnviar();
    await repo.intentarEnviar();
    expect(enviados, hasLength(2));
    hoy = await repo.deHoy();
    expect(hoy.every((v) => v.enviado), isTrue);
  });

  test('los viajes de ayer no cuentan hoy', () async {
    final repo = crear();
    await repo.enviar(asignacion: asignacion, viaje: viaje());
    ahora = ahora.add(const Duration(days: 1));
    expect(await repo.deHoy(), isEmpty);
  });

  test('leerNumero acepta coma y formatoM3 muestra coma', () {
    expect(leerNumero('7,5'), 7.5);
    expect(leerNumero(' 12 '), 12);
    expect(leerNumero('abc'), isNull);
    expect(formatoM3(12), '12');
    expect(formatoM3(13.5), '13,5');
    expect(formatoM3(7.25), '7,25');
  });

  test('borrador: no sale, no cuenta en el día y al enviarlo conserva id y hora', () async {
    final repo = crear();
    final id = await repo.guardarBorrador(viaje: viaje(firma: null));
    expect(enviados, isEmpty);
    await repo.intentarEnviar();
    expect(enviados, isEmpty);
    expect(await repo.deHoy(), isEmpty);

    ahora = ahora.add(const Duration(hours: 2));
    var b = await repo.borrador();
    expect(b!.clientId, id);
    expect(b.viaje.m3, 7.5);
    expect(b.viaje.horaCargue, DateTime.utc(2026, 12, 16, 13));
    // Se vuelve a guardar con más datos: mismo borrador.
    expect(await repo.guardarBorrador(viaje: viaje(firma: '/f.png', conductor: '/c.png'), borrador: b), id);
    b = await repo.borrador();
    expect(b!.viaje.firma, '/f.png');
    expect(b.viaje.firmaConductor, '/c.png');

    await repo.enviar(asignacion: asignacion, viaje: b.viaje, borrador: b);
    expect(await repo.borrador(), isNull);
    final p = enviados.single.$2;
    expect(p['client_id'], id);
    expect(p['capturado_en'], '2026-12-16T15:00:00.000Z');
    expect((await repo.deHoy()).single.enviado, isTrue);
  });

  test('descartar borra el borrador', () async {
    final repo = crear();
    await repo.guardarBorrador(viaje: viaje());
    await repo.descartarBorrador((await repo.borrador())!);
    expect(await repo.borrador(), isNull);
  });

  test('un borrador cuenta como sin enviar al cerrar sesión', () async {
    final repo = crear();
    await repo.guardarBorrador(viaje: viaje());
    expect(await cola.sinEnviar(), hasLength(1));
    expect(await cola.pendientes(), isEmpty);
  });
}
