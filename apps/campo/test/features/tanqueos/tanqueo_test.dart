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
    test('solo el encargado puede tanquear a bodega', () {
      expect(DatosCombustible.desde(datos())!.bodega?.obraId, 'o1');
      expect(DatosCombustible.desde(datos())!.obras, [(id: 'o1', nombre: 'Obra Prueba')], reason: 'datos viejos: solo la suya');
      final nuevos = datos()..['obras_bodega'] = [{'id': 'o1', 'nombre': 'Obra Prueba'}, {'id': 'o2', 'nombre': 'Mahates'}];
      expect(DatosCombustible.desde(nuevos)!.obras.map((o) => o.nombre), ['Obra Prueba', 'Mahates']);
      final operador = datos()..['perfil'] = {'id': 'op-1', 'rol': 'operador'};
      expect(DatosCombustible.desde(operador)!.bodega, isNull);
    });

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

  group('Permiso para tanquear por máquina (HU-31)', () {
    // El servidor ya manda solo sus máquinas autorizadas: VOL-01 (en Mahates) y RAN-01 (sin obra fija).
    Map<String, dynamic> operadorConPermiso() => {
          ...datos(),
          'perfil': {'id': 'op-1', 'rol': 'operador', 'nombre': 'Fredy'},
          'asignacion': {
            'obra': {'id': 'o1', 'nombre': 'Obra Prueba'},
            'equipo': {'id': 'e1', 'codigo': 'EXC-1'},
          },
          'tanquea': true,
          'equipos_tanqueo': ['e2', 'e3'],
          'obras_tanqueo': [
            {'id': 'o2', 'nombre': 'Mahates'},
          ],
          'equipos': [for (final e in datos()['equipos'] as List) if (e['id'] != 'e1') e],
        };

    test('el operador autorizado ve la pestaña; el encargado y el no autorizado no', () {
      expect(DatosCombustible.puedeTanquearAparte(operadorConPermiso()), isTrue);
      expect(DatosCombustible.puedeTanquearAparte({...operadorConPermiso(), 'tanquea': false}), isFalse);
      expect(DatosCombustible.puedeTanquearAparte({...datos(), 'tanquea': true}), isFalse);
      expect(DatosCombustible.puedeTanquearAparte(null), isFalse);
    });

    test('con solo máquinas sin obra fija también ve la pestaña', () {
      expect(DatosCombustible.puedeTanquearAparte({...operadorConPermiso(), 'obras_tanqueo': []}), isTrue);
    });

    test('servidor viejo (sin "tanquea"): decide por las obras', () {
      final viejo = {...operadorConPermiso()}..remove('tanquea');
      expect(DatosCombustible.puedeTanquearAparte(viejo), isTrue);
      expect(DatosCombustible.puedeTanquearAparte({...viejo, 'obras_tanqueo': null}), isFalse);
      expect(DatosCombustible.puedeTanquearAparte({...viejo, 'obras_tanqueo': []}), isFalse);
    });

    test('ve sus máquinas autorizadas, no la obra de su máquina', () {
      final d = DatosCombustible.desde(operadorConPermiso())!;
      expect(d.obraNombre, 'Mahates');
      expect(d.equiposAutorizados, {'e2', 'e3'});
      expect(d.deMiObra().map((e) => e.codigo), ['VOL-01', 'RAN-01']);
    });

    test('el encargado ve primero su obra y sus máquinas autorizadas de otra obra', () {
      final sinPermiso = DatosCombustible.desde({...datos(), 'equipos_tanqueo': <String>[]})!;
      expect(sinPermiso.deMiObra().map((e) => e.codigo), ['EXC-1', 'RAN-01']);
      final d = DatosCombustible.desde({
        ...datos(),
        'equipos_tanqueo': ['e2'],
        'obras_tanqueo': [
          {'id': 'o1', 'nombre': 'Obra Prueba'},
        ],
      })!;
      expect(d.obraNombre, 'Obra Prueba');
      expect(d.deMiObra().map((e) => e.codigo), ['EXC-1', 'VOL-01', 'RAN-01']);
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

    NuevoTanqueo t(EquipoTanqueo e, {String recibe = 'Fredy', String? firma = '/f.png', double galones = 55.1474, int? valor = 560000, double? precio, String? ciudad}) =>
        NuevoTanqueo(
          equipo: e,
          lectura: 1008.5,
          combustible: Combustible.acpm,
          galones: galones,
          valorCop: valor,
          precioGalon: precio,
          ciudad: ciudad,
          recibo: ' 140 ',
          entregadoA: recibe,
          firma: firma,
          fotos: const ['/1.jpg', '/2.jpg', '/3.jpg', '/4.jpg', '/5.jpg'],
        );

    test('al operador asignado va su id; galones a tres decimales; solo columnas reales', () async {
      await crear().enviar(despachadoPor: 'comb-1', t: t(equipos[0], recibe: ' fredy '));
      final (tabla, p) = enviados.single;
      expect(tabla, 'tanqueos');
      expect(p.keys.toSet(), {
        'client_id', 'despachado_por', 'equipo_id', 'obra_id', 'fecha', 'capturado_en', 'lectura',
        'combustible', 'galones', 'precio_galon', 'ciudad', 'valor_cop', 'recibo', 'entregado_a_id', 'entregado_a_nombre',
      });
      expect(p['entregado_a_id'], 'op-1');
      expect(p['entregado_a_nombre'], isNull);
      expect(p['galones'], 55.147);
      expect(p['recibo'], '140');
      expect(p['combustible'], 'ACPM');
      final adj = await db.select(db.adjuntosPendientes).get();
      expect(adj.where((a) => a.categoria == 'foto'), hasLength(4));
      expect(adj.where((a) => a.categoria == 'firma'), hasLength(1));
    });

    test('sin valor escrito: galones × precio; el precio y la ciudad quedan para el siguiente', () async {
      final repo = crear();
      expect(await repo.ultimoPrecio(), isNull);
      expect(await repo.ultimaCiudad(), isNull);
      await repo.enviar(despachadoPor: 'comb-1', t: t(equipos[0], galones: 55.147, valor: null, precio: 10880, ciudad: 'Mahates '));
      final p = enviados.single.$2;
      expect(p['precio_galon'], 10880);
      expect(p['valor_cop'], 599999);
      expect(await repo.ultimoPrecio(), 10880);
      expect(await repo.ultimaCiudad(), 'Mahates');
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
    expect(formatoGalones(55.147), '55,147');
    expect(formatoGalones(55.150), '55,15');
    expect(formatoPesos(600000), '600.000');
    expect(formatoPesos(950), '950');
    expect(formatoGalones(20), '20');
  });
}
