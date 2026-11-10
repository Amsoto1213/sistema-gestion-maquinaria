import 'package:campo/core/cola/cola_salida_repository.dart';
import 'package:campo/core/datos_campo/asignacion_campo.dart';
import 'package:campo/core/db/app_database.dart';
import 'package:campo/features/control_diario/reporte_diario_repository.dart';
import 'package:campo/features/control_diario/reporte_enviado_view.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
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

ReporteDeHoy reporte({
  bool enviado = false,
  bool fallido = false,
  int rechazos = 0,
  bool administradoraAvisada = false,
}) =>
    ReporteDeHoy(
      lecturaFinal: 1008.5,
      huboStandby: false,
      novedades: const [],
      novedadOtro: null,
      observaciones: null,
      enviado: enviado,
      firmado: false,
      aRevisar: false,
      fallido: fallido,
      rechazos: rechazos,
      administradoraAvisada: administradoraAvisada,
    );

void main() {
  group('repositorio', () {
    late AppDatabase db;
    late ColaSalidaRepository cola;
    late int programados;
    // 13 oct 2026, 10:00 en Colombia
    final ahora = DateTime.utc(2026, 10, 13, 15);

    ReporteDiarioRepository crear() => ReporteDiarioRepository(
          cola: cola,
          vaciarCola: () async => throw Exception('sin señal'),
          consultarRemoto: (fecha) async => throw Exception('sin señal'),
          programarEnvio: () async => programados++,
          ahora: () => ahora,
        );

    Future<String> enviarUno(ReporteDiarioRepository repo) => repo.enviar(
          asignacion: asignacion,
          lecturaFinal: 1008.5,
          huboStandby: false,
          novedades: const {},
          novedadOtro: '',
          observaciones: '',
        );

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      cola = ColaSalidaRepository(db);
      programados = 0;
    });

    tearDown(() => db.close());

    test('guardar un reporte deja programado el envío en segundo plano', () async {
      await enviarUno(crear());
      expect(programados, 1);
    });

    test('un reporte en fallido se muestra como fallido, no como pendiente', () async {
      final repo = crear();
      final id = await enviarUno(repo);
      for (var i = 0; i < ColaSalidaRepository.maxIntentos; i++) {
        await cola.marcarError(id, 'rechazado');
      }

      final hoy = await repo.reporteDeHoy();

      expect(hoy!.fallido, isTrue);
      expect(hoy.enviado, isFalse);
    });

    test('rechazado por el servidor cuenta los rechazos; sin señal no', () async {
      final repo = crear();
      final id = await enviarUno(repo);
      await cola.marcarError(id, 'sin señal', cuentaIntento: false);
      expect((await repo.reporteDeHoy())!.rechazos, 0);

      await cola.marcarError(id, 'rechazado');
      await cola.marcarError(id, 'rechazado');
      final hoy = await repo.reporteDeHoy();

      expect(hoy!.rechazos, 2);
      expect(hoy.fallido, isFalse);
    });

    test('reintentar lo devuelve a la cola y programa el envío', () async {
      final repo = crear();
      final id = await enviarUno(repo);
      for (var i = 0; i < ColaSalidaRepository.maxIntentos; i++) {
        await cola.marcarError(id, 'rechazado');
      }

      await repo.reintentarFallidos();

      expect((await cola.porClientId(id))!.estado, 'pendiente');
      expect(programados, 2);
      expect((await repo.reporteDeHoy())!.fallido, isFalse);
    });
  });

  group('vista', () {
    Future<void> pintar(WidgetTester tester, ReporteDeHoy r, {VoidCallback? onReintentar}) {
      return tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ReporteEnviadoView(
            reporte: r,
            etiquetaLectura: 'Horómetro final',
            onReintentar: onReintentar,
          ),
        ),
      ));
    }

    testWidgets('fallido: avisa y deja reintentar', (tester) async {
      var pulsado = false;
      await pintar(tester, reporte(fallido: true), onReintentar: () => pulsado = true);

      expect(find.text('No se pudo enviar. Avise a la administradora.'), findsOneWidget);
      await tester.tap(find.text('Reintentar'));
      expect(pulsado, isTrue);
    });

    testWidgets('fallido con el aviso en el servidor: dice que ya está avisada', (tester) async {
      await pintar(tester, reporte(fallido: true, administradoraAvisada: true));

      expect(find.text('No se pudo enviar. La administradora ya fue avisada.'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
    });

    testWidgets('pendiente: no ofrece reintentar', (tester) async {
      await pintar(tester, reporte());

      expect(find.text('Guardado en el celular. Se enviará cuando haya señal.'), findsOneWidget);
      expect(find.text('Reintentar'), findsNothing);
    });

    testWidgets('rechazado: dice cuándo reintenta, no que falta señal', (tester) async {
      await pintar(tester, reporte(rechazos: 2));

      expect(
        find.text('No se pudo enviar. Se volverá a intentar en unos 15 minutos (intento 2 de 5).'),
        findsOneWidget,
      );
      expect(find.textContaining('señal'), findsNothing);
      expect(find.text('Reintentar'), findsNothing);
    });
  });
}
