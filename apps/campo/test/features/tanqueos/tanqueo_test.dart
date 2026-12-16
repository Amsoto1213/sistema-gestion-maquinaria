import 'dart:io';

import 'package:campo/core/adjuntos/adjuntos_repository.dart';
import 'package:campo/core/cola/cola_salida_repository.dart';
import 'package:campo/core/cola/enviador_cola.dart';
import 'package:campo/core/db/app_database.dart';
import 'package:campo/features/tanqueos/datos_combustible.dart';
import 'package:campo/features/tanqueos/inicio_combustible_page.dart';
import 'package:campo/features/tanqueos/tanqueo_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> datos() => {
      'perfil': {'id': 'comb-1', 'rol': 'combustible', 'nombre': 'Encargado'},
      'asignacion': {
        'obra': {'id': 'o1', 'nombre': 'Obra Prueba'},
        'equipo': null,
      },
      'equipos': [
        {'id': 'e1', 'codigo': 'EXC-1', 'tipo': 'EXCAVADORA', 'clase': 'mayor', 'placa': null, 'unidad': 'h',
         'ultima_lectura': 1000, 'operador_id': 'op-1', 'operador_nombre': 'Fredy', 'obra_id': 'o1'},
        {'id': 'e2', 'codigo': 'VOL-01', 'tipo': 'VOLQUETA', 'clase': 'mayor', 'placa': 'ABC-123', 'unidad': 'km',
         'ultima_lectura': null, 'operador_id': 'vol-1', 'operador_nombre': 'Orlando', 'obra_id': 'o2'},
        {'id': 'e3', 'codigo': 'RAN-01', 'tipo': 'RANA', 'clase': 'menor', 'placa': null, 'unidad': 'ninguna',
         'ultima_lectura': null, 'operador_id': null, 'operador_nombre': null, 'obra_id': null},
      ],
      'solicitudes_pendientes': [
        {'client_id': 's2', 'equipo_id': 'e1', 'capturado_en': '2026-12-16T14:00:00Z', 'nota': null},
        {'client_id': 's1', 'equipo_id': 'e2', 'capturado_en': '2026-12-16T13:00:00Z', 'nota': 'en reserva'},
      ],
    };

void main() {
  group('DatosCombustible', () {
    test('lee obra, equipos y pedidos por antigüedad', () {
      final d = DatosCombustible.desde(datos())!;
      expect(d.perfilId, 'comb-1');
      expect(d.obraNombre, 'Obra Prueba');
      expect(d.equipos.map((e) => e.codigo), ['EXC-1', 'VOL-01', 'RAN-01']);
      expect(d.equipos[2].esMenor, isTrue);
      expect(d.solicitudes.map((s) => s.clientId), ['s1', 's2']);
    });

    test('sin buscar: los de su obra y los sin obra; el buscador ignora guiones', () {
      final d = DatosCombustible.desde(datos())!;
      expect(d.deMiObra().map((e) => e.codigo), ['EXC-1', 'RAN-01']);
      final vol = d.equipo('e2')!;
      expect(vol.coincide('abc123'), isTrue);
      expect(vol.coincide('vol01'), isTrue);
      expect(vol.coincide('EXC'), isFalse);
    });
  });

  group('TanqueoRepository', () {
    late AppDatabase db;
    late ColaSalidaRepository cola;
    late List<(String, Map<String, dynamic>)> enviados;
    late bool hayRed;
    final equipos = DatosCombustible.desde(datos())!.equipos;

    TanqueoRepository crear() {
      final env = EnviadorCola(cola, (tabla, p) async {
        if (!hayRed) throw const SocketException('sin señal');
        enviados.add((tabla, p));
      });
      return TanqueoRepository(
        cola: cola,
        vaciarCola: env.vaciar,
        adjuntos: AdjuntosRepository(db),
        ahora: () => DateTime.utc(2026, 12, 16, 15),
      );
    }

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      cola = ColaSalidaRepository(db);
      enviados = [];
      hayRed = true;
    });
    tearDown(() => db.close());

    NuevoTanqueo t(EquipoTanqueo e, {String recibe = 'Fredy', String? firma = '/f.png', double galones = 35.55}) =>
        NuevoTanqueo(
          equipo: e,
          lectura: 1008.5,
          combustible: Combustible.acpm,
          galones: galones,
          valorCop: 560000,
          entregadoA: recibe,
          firma: firma,
          fotos: const ['/1.jpg', '/2.jpg', '/3.jpg', '/4.jpg', '/5.jpg'],
        );

    test('al operador asignado va su id; galones a un decimal; solo columnas reales', () async {
      await crear().enviar(despachadoPor: 'comb-1', t: t(equipos[0], recibe: ' fredy '));
      final (tabla, p) = enviados.single;
      expect(tabla, 'tanqueos');
      expect(p.keys.toSet(), {
        'client_id', 'despachado_por', 'equipo_id', 'obra_id', 'fecha', 'capturado_en', 'lectura',
        'combustible', 'galones', 'valor_cop', 'entregado_a_id', 'entregado_a_nombre',
      });
      expect(p['entregado_a_id'], 'op-1');
      expect(p['entregado_a_nombre'], isNull);
      expect(p['galones'], 35.6);
      expect(p['combustible'], 'ACPM');
      final adj = await db.select(db.adjuntosPendientes).get();
      expect(adj.where((a) => a.categoria == 'foto'), hasLength(4));
      expect(adj.where((a) => a.categoria == 'firma'), hasLength(1));
    });

    test('otra persona recibe: va su nombre; sin firma queda anotado', () async {
      await crear().enviar(despachadoPor: 'comb-1', t: t(equipos[0], recibe: 'Pedro Pérez', firma: null));
      final p = enviados.single.$2;
      expect(p['entregado_a_id'], isNull);
      expect(p['entregado_a_nombre'], 'Pedro Pérez ${TanqueoRepository.notaSinFirma}');
    });

    test('sin señal queda en la cola y un pedido del equipo deja de verse', () async {
      hayRed = false;
      final repo = crear();
      await repo.enviar(despachadoPor: 'comb-1', t: t(equipos[0]));
      expect(enviados, isEmpty);
      final hoy = await repo.deHoy();
      expect(hoy.single.enviado, isFalse);
      final pendientes = pendientesSinAtender(DatosCombustible.desde(datos())!.solicitudes, hoy);
      expect(pendientes.map((s) => s.clientId), ['s1']);
    });

    test('un tanqueo anterior al pedido no lo atiende', () {
      final s = DatosCombustible.desde(datos())!.solicitudes;
      final viejo = TanqueoDeHoy(
        clientId: 'x', capturadoEn: DateTime.utc(2026, 12, 16, 12), equipoId: 'e1', galones: 10, enviado: true, fallido: false);
      expect(pendientesSinAtender(s, [viejo]), hasLength(2));
    });
  });

  test('haceCuanto y formatoGalones', () {
    final a = DateTime.utc(2026, 12, 16, 15);
    expect(haceCuanto(a.subtract(const Duration(seconds: 20)), a), '1 min');
    expect(haceCuanto(a.subtract(const Duration(minutes: 45)), a), '45 min');
    expect(haceCuanto(a.subtract(const Duration(hours: 3)), a), '3 h');
    expect(haceCuanto(a.subtract(const Duration(days: 2)), a), '2 días');
    expect(formatoGalones(35.6), '35,6');
    expect(formatoGalones(20), '20');
  });
}
