import 'package:flutter_test/flutter_test.dart';
import 'package:sgs_controlador_360/core/fecha_honduras.dart';
import 'package:sgs_controlador_360/features/rrhh/rrhh_service.dart';

AsistenciaRrhh tardanza(
  String id,
  String fecha, {
  bool? compensada,
  DateTime? creado,
}) => AsistenciaRrhh(
  id: id,
  guardiaId: 'g',
  guardia: 'G',
  puesto: 'P',
  fecha: fecha,
  estado: 'tardo',
  horaLlegada: null,
  minutosTarde: 10,
  sinCarnet: false,
  fotoRuta: null,
  motivoAusencia: null,
  tardanzaCompensada: compensada,
  salidaAnticipada: false,
  creadoEn: creado,
);

TardanzaHistorial t(String fecha, {bool? compensada}) =>
    TardanzaHistorial(fecha: fecha, minutos: 10, compensada: compensada);

void main() {
  group('fechas', () {
    test('sumarDias cruza meses y años', () {
      expect(sumarDias('2026-12-01', -1), '2026-11-30');
      expect(sumarDias('2026-01-01', -1), '2025-12-31');
      expect(sumarDias('2026-12-01', -30), '2026-11-01');
      expect(sumarDias('2028-03-01', -1), '2028-02-29'); // año bisiesto
    });

    test('fechaCorta', () {
      expect(fechaCorta('2026-12-01'), '01/12/2026');
    });
  });

  group('reincidencia 30/90 días', () {
    const hoy = '2026-12-01';

    test('cuenta por ventana, incluye el borde y excluye lo de afuera', () {
      final r = resumenReincidencia([
        t('2026-12-01'), // hoy
        t('2026-11-15'),
        t('2026-11-01'), // justo 30 días atrás: cuenta en 30
        t('2026-10-31'), // 31 días: solo en 90
        t('2026-09-02'), // 90 días atrás: cuenta en 90
        t('2026-09-01'), // 91 días: fuera
        t('2026-12-02'), // futura: fuera
      ], hoy);
      expect(r.en30, 3);
      expect(r.en90, 5);
      expect(r.reincidente, isTrue);
    });

    test('menos de 3 en 30 días no es reincidente', () {
      final r = resumenReincidencia([
        t('2026-11-20'),
        t('2026-11-25'),
        t('2026-10-01'),
      ], hoy);
      expect(r.en30, 2);
      expect(r.en90, 3);
      expect(r.reincidente, isFalse);
    });

    test('la lista de fechas va de la más reciente a la más antigua', () {
      final r = resumenReincidencia([
        t('2026-10-01', compensada: true),
        t('2026-11-25', compensada: false),
        t('2026-11-10'),
      ], hoy);
      expect(r.fechas.map((f) => f.fecha), [
        '2026-11-25',
        '2026-11-10',
        '2026-10-01',
      ]);
      expect(r.fechas.map((f) => f.compensada), [false, null, true]);
    });
  });

  test('ordenamiento: pendientes primero, fecha reciente arriba', () {
    final lista = ordenarTardanzas([
      tardanza('res-nueva', '2026-11-30', compensada: true),
      tardanza('pend-vieja', '2026-11-20'),
      tardanza('res-vieja', '2026-11-25', compensada: false),
      tardanza(
        'pend-nueva-tarde',
        '2026-11-29',
        creado: DateTime.utc(2026, 11, 29, 20),
      ),
      tardanza(
        'pend-nueva-temprano',
        '2026-11-29',
        creado: DateTime.utc(2026, 11, 29, 14),
      ),
    ]);
    expect(lista.map((a) => a.id), [
      'pend-nueva-tarde',
      'pend-nueva-temprano',
      'pend-vieja',
      'res-nueva',
      'res-vieja',
    ]);
  });

  group('validaciones', () {
    test('motivo: mínimo 5 letras sin contar espacios a los lados', () {
      expect(validarMotivo(''), isNotNull);
      expect(validarMotivo('  abcd  '), isNotNull);
      expect(validarMotivo('abcde'), isNull);
      expect(validarMotivo('  Llegó tarde por lluvia '), isNull);
    });

    test('minutos de tardanza: entero mayor que 0', () {
      expect(validarMinutosTarde(''), isNotNull);
      expect(validarMinutosTarde('0'), isNotNull);
      expect(validarMinutosTarde('-3'), isNotNull);
      expect(validarMinutosTarde('abc'), isNotNull);
      expect(validarMinutosTarde('15'), isNull);
    });

    test('fecha de falta manual: hasta 45 días atrás y no futura', () {
      const hoy = '2026-12-01';
      expect(validarFechaFalta(hoy, hoy), isNull);
      expect(validarFechaFalta('2026-10-17', hoy), isNull); // 45 días
      expect(validarFechaFalta('2026-10-16', hoy), isNotNull); // 46 días
      expect(validarFechaFalta('2026-12-02', hoy), isNotNull); // futura
    });

    test('búsqueda por nombre sin tildes ni mayúsculas', () {
      expect(coincideNombre('José Martínez', 'jose mar'), isTrue);
      expect(coincideNombre('ANA PEÑA', 'pena'), isTrue);
      expect(coincideNombre('Ana Peña', ''), isTrue);
      expect(coincideNombre('Ana Peña', 'luis'), isFalse);
    });
  });

  test('hora de llegada: timestamptz a hora de Honduras o time tal cual', () {
    expect(textoHoraLlegada('2026-12-01T14:05:00+00:00'), '08:05');
    expect(textoHoraLlegada('07:30:00'), '07:30');
    expect(textoHoraLlegada(null), isNull);
  });
}
