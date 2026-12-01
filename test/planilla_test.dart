import 'package:flutter_test/flutter_test.dart';
import 'package:sgs_controlador_360/features/rrhh/planilla_service.dart';
import 'package:sgs_controlador_360/features/rrhh/rrhh_service.dart';

AsistenciaRrhh asistencia({
  String estado = 'tardo',
  bool? compensada,
  bool salidaAnticipada = false,
}) => AsistenciaRrhh(
  id: 'a',
  guardiaId: 'g',
  guardia: 'G',
  puesto: 'P',
  fecha: '2026-11-10',
  estado: estado,
  horaLlegada: null,
  minutosTarde: estado == 'tardo' ? 10 : 0,
  sinCarnet: false,
  fotoRuta: null,
  motivoAusencia: null,
  tardanzaCompensada: compensada,
  salidaAnticipada: salidaAnticipada,
  creadoEn: null,
);

SalarioGuardia salario(String desde, double monto) => SalarioGuardia(
  guardiaId: 'g',
  salarioDiario: monto,
  vigenteDesde: desde,
  creadoEn: null,
);

void main() {
  group('fin de quincena', () {
    test('finDeMes con meses de 28, 29, 30 y 31 días', () {
      expect(finDeMes(2026, 2), 28);
      expect(finDeMes(2028, 2), 29); // bisiesto
      expect(finDeMes(2100, 2), 28); // múltiplo de 100, no bisiesto
      expect(finDeMes(2000, 2), 29); // múltiplo de 400, bisiesto
      expect(finDeMes(2026, 4), 30);
      expect(finDeMes(2026, 11), 30);
      expect(finDeMes(2026, 1), 31);
      expect(finDeMes(2026, 12), 31);
    });

    test('segunda quincena termina el último día del mes', () {
      expect(const Quincena(2026, 2, false).hasta, '2026-02-28');
      expect(const Quincena(2028, 2, false).hasta, '2028-02-29');
      expect(const Quincena(2026, 4, false).hasta, '2026-04-30');
      expect(const Quincena(2026, 12, false).hasta, '2026-12-31');
      expect(const Quincena(2026, 12, false).desde, '2026-12-16');
    });

    test('primera quincena es 1–15', () {
      const q = Quincena(2026, 3, true);
      expect(q.desde, '2026-03-01');
      expect(q.hasta, '2026-03-15');
    });

    test('deFecha: el 15 es primera, el 16 es segunda', () {
      expect(Quincena.deFecha('2026-11-15'), const Quincena(2026, 11, true));
      expect(Quincena.deFecha('2026-11-16'), const Quincena(2026, 11, false));
      expect(Quincena.deFecha('2026-02-28'), const Quincena(2026, 2, false));
    });

    test('mes anterior/siguiente cruza el año y conserva el tramo', () {
      expect(
        const Quincena(2026, 1, false).mesAnterior(),
        const Quincena(2025, 12, false),
      );
      expect(
        const Quincena(2026, 12, true).mesSiguiente(),
        const Quincena(2027, 1, true),
      );
      expect(const Quincena(2026, 2, false).texto, '16–28 febrero 2026');
    });
  });

  group('formato de lempiras', () {
    test('separador de miles y 2 decimales', () {
      expect(formatoLempiras(0), 'L 0.00');
      expect(formatoLempiras(5), 'L 5.00');
      expect(formatoLempiras(450.5), 'L 450.50');
      expect(formatoLempiras(999.99), 'L 999.99');
      expect(formatoLempiras(1000), 'L 1,000.00');
      expect(formatoLempiras(1234.56), 'L 1,234.56');
      expect(formatoLempiras(1234567.8), 'L 1,234,567.80');
    });

    test('redondea a centavos y respeta negativos', () {
      expect(formatoLempiras(0.005), 'L 0.01');
      expect(formatoLempiras(999.999), 'L 1,000.00');
      expect(formatoLempiras(-1500.25), '-L 1,500.25');
    });
  });

  group('impacto en el pago', () {
    test('sin salario: no hay valor ni descuento', () {
      const i = ImpactoPago(
        salarioDiario: null,
        vigenteDesde: null,
        yaHayDescuentoEsaFecha: false,
      );
      expect(i.sinSalario, isTrue);
      expect(i.valorDia, isNull);
      expect(i.descuentoAdicional, isNull);
    });

    test('descuenta un día si esa fecha no tenía descuento', () {
      const i = ImpactoPago(
        salarioDiario: 450,
        vigenteDesde: '2026-01-01',
        yaHayDescuentoEsaFecha: false,
      );
      expect(i.valorDia, 450);
      expect(i.descuentoAdicional, 450);
    });

    test('0 adicional si ya se descontaba ese día (un día por fecha)', () {
      const i = ImpactoPago(
        salarioDiario: 450,
        vigenteDesde: '2026-01-01',
        yaHayDescuentoEsaFecha: true,
      );
      expect(i.valorDia, 450);
      expect(i.descuentoAdicional, 0);
    });

    test('otra causa en la misma asistencia', () {
      expect(
        otraCausaEnLaMismaAsistencia(
          asistencia(salidaAnticipada: true),
          CausaDescuento.tardanza,
        ),
        isTrue,
      );
      expect(
        otraCausaEnLaMismaAsistencia(asistencia(), CausaDescuento.tardanza),
        isFalse,
      );
      expect(
        otraCausaEnLaMismaAsistencia(
          asistencia(estado: 'no_asistio'),
          CausaDescuento.salidaAnticipada,
        ),
        isTrue,
      );
      expect(
        otraCausaEnLaMismaAsistencia(
          asistencia(compensada: false),
          CausaDescuento.salidaAnticipada,
        ),
        isTrue,
      );
      // Tardanza compensada o pendiente no descuenta.
      expect(
        otraCausaEnLaMismaAsistencia(
          asistencia(compensada: true),
          CausaDescuento.salidaAnticipada,
        ),
        isFalse,
      );
      expect(
        otraCausaEnLaMismaAsistencia(
          asistencia(),
          CausaDescuento.salidaAnticipada,
        ),
        isFalse,
      );
    });
  });

  group('salario vigente por fecha', () {
    final historial = [
      salario('2026-01-01', 400),
      salario('2026-11-16', 500),
      salario('2026-06-01', 450),
    ];

    test('toma el más reciente con vigente_desde <= fecha', () {
      expect(salarioVigente(historial, '2026-03-10')!.salarioDiario, 400);
      expect(salarioVigente(historial, '2026-11-15')!.salarioDiario, 450);
      expect(salarioVigente(historial, '2026-12-01')!.salarioDiario, 500);
    });

    test('el día exacto de vigencia ya cuenta', () {
      expect(salarioVigente(historial, '2026-06-01')!.salarioDiario, 450);
      expect(salarioVigente(historial, '2026-11-16')!.salarioDiario, 500);
    });

    test('antes del primer salario o sin historial: null', () {
      expect(salarioVigente(historial, '2025-12-31'), isNull);
      expect(salarioVigente(const [], '2026-12-01'), isNull);
    });
  });

  group('validación del salario', () {
    test('válidos', () {
      expect(validarSalario('450'), isNull);
      expect(validarSalario('450.5'), isNull);
      expect(validarSalario('450.50'), isNull);
      expect(validarSalario(' 1,234.56 '), isNull);
      expect(validarSalario('L 450'), isNull);
      expect(validarSalario('99999.99'), isNull);
    });

    test('inválidos', () {
      expect(validarSalario(''), isNotNull);
      expect(validarSalario('abc'), isNotNull);
      expect(validarSalario('0'), isNotNull);
      expect(validarSalario('-5'), isNotNull);
      expect(validarSalario('100000'), isNotNull);
      expect(validarSalario('450.123'), isNotNull);
    });

    test('leerSalario quita comas y la L', () {
      expect(leerSalario('1,234.50'), 1234.5);
      expect(leerSalario('L 450'), 450);
      expect(leerSalario('x'), isNull);
    });
  });

  group('totales de planilla', () {
    LineaPlanilla linea({
      double? salario = 450,
      int pendientes = 0,
      int descuento = 0,
    }) => LineaPlanilla(
      guardiaId: 'g',
      nombre: 'G',
      diasProgramados: 15,
      diasVerificados: 10,
      ausencias: descuento,
      salidasAnticipadas: 0,
      tardanzasNoCompensadas: 0,
      tardanzasPendientes: pendientes,
      diasDescuento: descuento,
      salarioDiario: salario,
      bruto: (salario ?? 0) * 15,
      descuento: (salario ?? 0) * descuento,
      neto: (salario ?? 0) * (15 - descuento),
    );

    test('suma y permite cerrar solo sin pendientes y todos con salario', () {
      final t = totalesPlanilla([linea(descuento: 2), linea()]);
      expect(t.guardias, 2);
      expect(t.diasDescuento, 2);
      expect(t.bruto, 13500);
      expect(t.descuento, 900);
      expect(t.neto, 12600);
      expect(t.sePuedeCerrar, isTrue);
      expect(totalesPlanilla([linea(pendientes: 1)]).sePuedeCerrar, isFalse);
      expect(totalesPlanilla([linea(salario: null)]).sePuedeCerrar, isFalse);
      expect(totalesPlanilla([linea(salario: 0)]).sePuedeCerrar, isFalse);
      expect(totalesPlanilla(const []).sePuedeCerrar, isFalse);
      expect(linea(descuento: 2).diasAPagar, 13);
    });
  });
}
