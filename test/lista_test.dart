import 'package:flutter_test/flutter_test.dart';
import 'package:sgs_controlador_360/core/fecha_honduras.dart';
import 'package:sgs_controlador_360/features/supervisor/lista_service.dart';

/// Instante UTC cuya hora en Honduras (UTC-6) es hh:mm del 1/dic/2026.
DateTime hn(int hh, int mm) =>
    DateTime.utc(2026, 12, 1, 12).add(Duration(hours: hh - 6, minutes: mm));

void main() {
  group('estaEnTurno (hora de Honduras)', () {
    test('turno de día: dentro, en la entrada y en la salida', () {
      expect(estaEnTurno('06:00:00', '18:00:00', hn(10, 0)), isTrue);
      expect(estaEnTurno('06:00:00', '18:00:00', hn(6, 0)), isTrue);
      expect(estaEnTurno('06:00:00', '18:00:00', hn(18, 0)), isFalse);
      expect(estaEnTurno('06:00:00', '18:00:00', hn(5, 59)), isFalse);
    });

    test('turno que cruza la medianoche', () {
      expect(estaEnTurno('18:00:00', '06:00:00', hn(23, 30)), isTrue);
      expect(estaEnTurno('18:00:00', '06:00:00', hn(2, 0)), isTrue);
      expect(estaEnTurno('18:00:00', '06:00:00', hn(6, 0)), isFalse);
      expect(estaEnTurno('18:00:00', '06:00:00', hn(12, 0)), isFalse);
    });

    test('usa la hora de Honduras, no la UTC', () {
      // 13:00 UTC = 07:00 en Honduras
      expect(
        estaEnTurno('06:00', '12:00', DateTime.utc(2026, 12, 1, 13)),
        isTrue,
      );
    });
  });

  test('día de la semana de Honduras (1 = lunes)', () {
    // 2026-12-01 es martes; a las 03:00 UTC en Honduras aún es lunes.
    expect(diaSemanaHonduras(DateTime.utc(2026, 12, 1, 12)), 2);
    expect(diaSemanaHonduras(DateTime.utc(2026, 12, 1, 3)), 1);
  });

  test('estado desde la columna asistencias.estado', () {
    expect(estadoDesdeTexto(null), EstadoAsistencia.pendiente);
    expect(estadoDesdeTexto('asistio'), EstadoAsistencia.presente);
    expect(estadoDesdeTexto('tardo'), EstadoAsistencia.tardo);
    expect(estadoDesdeTexto('no_asistio'), EstadoAsistencia.ausente);
  });

  test('texto de Tardó con minutos y turno corto', () {
    const g = GuardiaEnLista(
      asignacionId: 'a',
      nombre: 'Ana López',
      fotoRuta: 'pendiente.jpg',
      horaEntrada: '06:00:00',
      horaSalida: '18:00:00',
      diasLibres: [7],
      estado: EstadoAsistencia.tardo,
      minutosTarde: 12,
      sinCarnet: false,
    );
    expect(g.textoEstado, 'Tardó (12 min)');
    expect(g.turno, '06:00 a 18:00');
    expect(g.tieneFoto, isFalse);
    expect(g.diaLibreHoy(DateTime.utc(2026, 12, 6, 12)), isTrue); // domingo
    expect(g.diaLibreHoy(DateTime.utc(2026, 12, 1, 12)), isFalse);
  });

  test('iniciales', () {
    expect(inicialesDe('ana maría lópez'), 'AM');
    expect(inicialesDe('  Pedro  '), 'P');
    expect(inicialesDe(''), '?');
  });

  test('ruta de evidencia sin el nombre del bucket', () {
    final r = rutaEvidencia(
      empresaId: 'emp',
      uid: 'u1',
      visitaId: 'v1',
      asignacionId: 'a1',
      momento: DateTime.fromMillisecondsSinceEpoch(1764590000000),
    );
    expect(r, 'emp/u1/v1_a1_1764590000000.jpg');
  });
}
