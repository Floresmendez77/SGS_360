import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sgs_controlador_360/core/errores.dart';
import 'package:sgs_controlador_360/features/monitoreo/alertas_tab.dart';
import 'package:sgs_controlador_360/features/monitoreo/monitoreo_service.dart';
import 'package:sgs_controlador_360/features/supervisores/supervisores_service.dart';

PuntualidadSupervisor p(String nombre, double? pct) => PuntualidadSupervisor(
  supervisorId: nombre,
  codigoEmpleado: '',
  supervisorNombre: nombre,
  regionId: null,
  paradas: 10,
  aTiempo: 0,
  tardes: 0,
  sinVisita: 0,
  pendientes: 0,
  minutosTardeTotal: 0,
  visitasCompletas: 0,
  visitasIncompletas: 0,
  cumplimientoPct: pct,
);

LlegadaSupervisor l(String situacion, {String? hora, String sup = 'Ana'}) =>
    LlegadaSupervisor(
      fecha: '2026-12-02',
      supervisorId: sup,
      codigoEmpleado: '',
      supervisorNombre: sup,
      regionId: null,
      puestoId: 'p',
      puestoNombre: 'Banco',
      horaEsperada: hora,
      horaLlegada: null,
      minutosTarde: null,
      situacion: situacion,
      visitaId: null,
      visitaEstado: null,
    );

void main() {
  group('chip de situación', () {
    test('texto y color por situación', () {
      expect(chipSituacion('a_tiempo', null), (
        texto: 'A tiempo',
        tono: TonoSituacion.verde,
      ));
      expect(chipSituacion('tarde', 22), (
        texto: 'Tarde 22 min',
        tono: TonoSituacion.naranja,
      ));
      expect(chipSituacion('sin_visita', null), (
        texto: 'Sin visita',
        tono: TonoSituacion.rojo,
      ));
      expect(chipSituacion('pendiente', null), (
        texto: 'Pendiente',
        tono: TonoSituacion.gris,
      ));
      expect(chipSituacion('otra', null).tono, TonoSituacion.gris);
    });

    test('"Tarde X min"', () {
      expect(textoTarde(16), 'Tarde 16 min');
      expect(textoTarde(120), 'Tarde 120 min');
      expect(chipSituacion('tarde', null).texto, 'Tarde 0 min');
    });
  });

  group('lectura de filas del RPC', () {
    test('llegadas_supervisores', () {
      final r = LlegadaSupervisor.desdeFila({
        'fecha': '2026-12-02',
        'supervisor_id': 's1',
        'codigo_empleado': 'SUP001',
        'supervisor_nombre': 'Luis',
        'region_id': null,
        'puesto_id': 'p1',
        'puesto_nombre': 'Banco',
        'hora_esperada': '07:30:00',
        'hora_llegada': '2026-12-02T13:52:00+00:00', // 07:52 en Honduras
        'minutos_tarde': 22,
        'situacion': 'tarde',
        'visita_id': 'v1',
        'visita_estado': 'completa',
      });
      expect(r.horaEsperada, '07:30');
      expect(r.horaLlegada, '07:52');
      expect(r.chip.texto, 'Tarde 22 min');
    });

    test('puntualidad_supervisores con porcentaje nulo o en texto', () {
      final a = PuntualidadSupervisor.desdeFila({
        'supervisor_id': 's1',
        'supervisor_nombre': 'Luis',
        'paradas': 4,
        'cumplimiento_pct': '87.5',
      });
      expect(a.cumplimientoPct, 87.5);
      expect(a.textoCumplimiento, '87.5 %');
      expect(a.fraccion, closeTo(0.875, 0.0001));
      final b = PuntualidadSupervisor.desdeFila({
        'supervisor_id': 's2',
        'cumplimiento_pct': null,
      });
      expect(b.cumplimientoPct, isNull);
      expect(b.textoCumplimiento, '—');
      expect(b.fraccion, 0);
      expect(p('x', 100).textoCumplimiento, '100 %');
    });
  });

  group('orden por cumplimiento', () {
    test('de menor a mayor, sin porcentaje al final, empate por nombre', () {
      final r = ordenarPorCumplimiento([
        p('Zoe', 90),
        p('Sin datos', null),
        p('beto', 50),
        p('Ana', 50),
        p('Carla', 100),
      ]);
      expect(r.map((x) => x.supervisorNombre), [
        'Ana',
        'beto',
        'Zoe',
        'Carla',
        'Sin datos',
      ]);
    });
  });

  group('rango por defecto (mes actual)', () {
    test('del día 1 hasta hoy', () {
      expect(rangoMesActual('2026-12-02'), (
        desde: '2026-12-01',
        hasta: '2026-12-02',
      ));
      expect(rangoMesActual('2026-02-28'), (
        desde: '2026-02-01',
        hasta: '2026-02-28',
      ));
      expect(rangoMesActual('2027-01-01'), (
        desde: '2027-01-01',
        hasta: '2027-01-01',
      ));
    });

    test('máximo 62 días', () {
      expect(diasDelRango('2026-12-01', '2026-12-31'), 31);
      expect(validarRango('2026-11-01', '2026-12-31'), isNull); // 61
      expect(validarRango('2026-11-01', '2027-01-01'), isNull); // 62
      expect(validarRango('2026-11-01', '2027-01-02'), isNotNull); // 63
      expect(validarRango('2026-12-02', '2026-12-01'), isNotNull);
    });
  });

  group('otros', () {
    test('contadores y orden del día', () {
      final lista = [
        l('a_tiempo', hora: '08:00', sup: 'B'),
        l('tarde', hora: '07:00'),
        l('sin_visita'),
        l('pendiente', hora: '09:00'),
        l('a_tiempo', hora: '07:00', sup: 'Z'),
      ];
      expect(contarSituaciones(lista), (
        aTiempo: 2,
        tarde: 1,
        sinVisita: 1,
        pendientes: 1,
      ));
      expect(ordenarLlegadas(lista).map((x) => x.situacion), [
        'tarde', // 07:00 Ana
        'a_tiempo', // 07:00 Z
        'a_tiempo', // 08:00
        'pendiente', // 09:00
        'sin_visita', // sin hora al final
      ]);
    });

    test('fecha de ruta: hoy hasta 30 días', () {
      const hoy = '2026-12-02';
      expect(validarFechaRuta(hoy, hoy), isNull);
      expect(validarFechaRuta('2027-01-01', hoy), isNull); // 30 días
      expect(validarFechaRuta('2027-01-02', hoy), isNotNull);
      expect(validarFechaRuta('2026-12-01', hoy), isNotNull);
      expect(validarOrden('1'), isNull);
      expect(validarOrden('0'), isNotNull);
      expect(horaParaServidor('07:30'), '07:30:00');
    });

    test('alerta supervisor_tarde con nombre, filtro e ícono propios', () {
      expect(tiposAlerta, contains('supervisor_tarde'));
      expect(nombreTipoAlerta('supervisor_tarde'), 'Supervisor tarde');
      final icono = iconoTipoAlerta('supervisor_tarde');
      expect(icono, isNot(Icons.notifications_outlined));
      for (final t in tiposAlerta.where((t) => t != 'supervisor_tarde')) {
        expect(iconoTipoAlerta(t), isNot(icono), reason: t);
      }
    });

    test('errores técnicos nuevos sin texto técnico', () {
      expect(
        traducirErrorBase('PGRST203', 'Could not choose the best candidate'),
        contains('dos versiones'),
      );
      const m = 'La fecha debe ser de hoy hasta 30 días adelante';
      expect(traducirErrorBase('P0001', m), m);
    });
  });
}
