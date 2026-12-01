import 'package:flutter_test/flutter_test.dart';
import 'package:sgs_controlador_360/core/fecha_honduras.dart';
import 'package:sgs_controlador_360/features/monitoreo/monitoreo_service.dart';

Alerta alerta(
  String id, {
  String tipo = 'guardia_tarde',
  bool atendida = false,
  required DateTime creado,
  DateTime? atendidaEn,
}) => Alerta(
  id: id,
  tipo: tipo,
  mensaje: 'm$id',
  puesto: 'P',
  supervisor: 'S',
  atendida: atendida,
  creadoEn: creado,
  atendidaEn: atendidaEn,
);

VisitaMonitoreo visita(
  String id,
  String estado,
  DateTime llegada, {
  int? minutos,
  double? distancia,
}) => VisitaMonitoreo(
  id: id,
  puesto: 'P',
  supervisor: 'S',
  estado: estado,
  llegadaEn: llegada,
  salidaEn: null,
  minutosPermanencia: minutos,
  distanciaSalidaMetros: distancia,
  tiempoMinimoMinutos: 15,
  radioMetros: 100,
);

void main() {
  group('rango UTC del día de Honduras', () {
    test('a las 23:59 de Honduras sigue siendo el mismo día', () {
      // 1/dic 23:59 HN = 2/dic 05:59 UTC
      final r = rangoUtcDeHoy(DateTime.utc(2026, 12, 2, 5, 59));
      expect(r.desde, '2026-12-01T06:00:00.000Z');
      expect(r.hasta, '2026-12-02T06:00:00.000Z');
    });

    test('a las 00:00 de Honduras empieza el día nuevo', () {
      final r = rangoUtcDeHoy(DateTime.utc(2026, 12, 2, 6, 0));
      expect(r.desde, '2026-12-02T06:00:00.000Z');
      expect(r.hasta, '2026-12-03T06:00:00.000Z');
    });

    test('momentoHonduras: solo hora si es hoy, con fecha si no', () {
      final ahora = DateTime.utc(2026, 12, 1, 18); // 12:00 HN
      expect(momentoHonduras(DateTime.utc(2026, 12, 1, 14, 5), ahora), '08:05');
      // 1/dic 03:00 UTC = 30/nov 21:00 HN
      expect(
        momentoHonduras(DateTime.utc(2026, 12, 1, 3, 0), ahora),
        '30/11 21:00',
      );
    });
  });

  group('motivo de incompleta', () {
    test('estadía corta y salida lejos', () {
      expect(
        motivosDeIncompleta(minutos: 8, minimo: 15, distancia: 180, radio: 100),
        [
          'Estuviste 8 min (mínimo 15)',
          'Saliste a 180 m del puesto (máximo 100 m)',
        ],
      );
    });

    test('solo lo que no cumple', () {
      expect(
        motivosDeIncompleta(
          minutos: 30,
          minimo: 15,
          distancia: 250,
          radio: 100,
        ),
        ['Saliste a 250 m del puesto (máximo 100 m)'],
      );
      expect(
        motivosDeIncompleta(
          minutos: 15,
          minimo: 15,
          distancia: 100,
          radio: 100,
        ),
        isEmpty,
      );
    });

    test('sin datos no inventa motivos', () {
      expect(
        motivosDeIncompleta(
          minutos: null,
          minimo: 15,
          distancia: null,
          radio: 100,
        ),
        isEmpty,
      );
    });

    test('la visita usa los límites de su puesto', () {
      final v = visita(
        '1',
        'incompleta',
        DateTime.utc(2026, 12, 1, 14),
        minutos: 5,
        distancia: 20,
      );
      expect(v.motivosIncompleta, ['Estuviste 5 min (mínimo 15)']);
    });
  });

  group('ordenamiento', () {
    test('alertas: pendientes nuevas arriba, luego atendidas', () {
      final t = DateTime.utc(2026, 12, 1, 14);
      final lista = ordenarAlertas([
        alerta(
          'a1',
          atendida: true,
          creado: t,
          atendidaEn: t.add(const Duration(hours: 1)),
        ),
        alerta('p-vieja', creado: t),
        alerta(
          'a2',
          atendida: true,
          creado: t,
          atendidaEn: t.add(const Duration(hours: 2)),
        ),
        alerta('p-nueva', creado: t.add(const Duration(minutes: 30))),
      ]);
      expect(lista.map((a) => a.id), ['p-nueva', 'p-vieja', 'a2', 'a1']);
    });

    test('visitas: en curso, completas, incompletas', () {
      final t = DateTime.utc(2026, 12, 1, 14);
      final lista = ordenarVisitas([
        visita('inc', 'incompleta', t),
        visita('comp-vieja', 'completa', t),
        visita('curso', 'en_curso', t),
        visita('comp-nueva', 'completa', t.add(const Duration(hours: 1))),
      ]);
      expect(lista.map((v) => v.id), [
        'curso',
        'comp-nueva',
        'comp-vieja',
        'inc',
      ]);
    });
  });

  group('filtro por tipo', () {
    final t = DateTime.utc(2026, 12, 1, 14);
    final alertas = [
      alerta('1', tipo: 'novedad_grave', creado: t),
      alerta('2', tipo: 'guardia_tarde', creado: t),
      alerta('3', tipo: 'salida_fuera_radio', creado: t),
    ];

    test('sin tipos elegidos muestra todas', () {
      expect(filtrarPorTipo(alertas, {}).length, 3);
    });

    test('con tipos elegidos muestra solo esos', () {
      expect(
        filtrarPorTipo(alertas, {
          'novedad_grave',
          'salida_fuera_radio',
        }).map((a) => a.id),
        ['1', '3'],
      );
    });

    test('rojo solo para novedad grave y salida fuera del radio', () {
      expect(esAlertaRoja('novedad_grave'), isTrue);
      expect(esAlertaRoja('salida_fuera_radio'), isTrue);
      expect(esAlertaRoja('guardia_tarde'), isFalse);
    });
  });

  test('minutos en vivo de una visita en curso', () {
    final v = visita('1', 'en_curso', DateTime.utc(2026, 12, 1, 14));
    expect(v.minutos(DateTime.utc(2026, 12, 1, 14, 42)), 42);
  });
}
