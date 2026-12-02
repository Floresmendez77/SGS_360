import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sgs_controlador_360/core/tema.dart';
import 'package:sgs_controlador_360/features/admin/admin_service.dart';
import 'package:sgs_controlador_360/features/ausencias/ausencias_service.dart';
import 'package:sgs_controlador_360/features/ausencias/ausencias_widgets.dart';
import 'package:sgs_controlador_360/features/dotacion/dotacion_service.dart';

PuestoAdmin pa(String nombre, String region, {bool activo = true}) =>
    PuestoAdmin.desdeFila({
      'puesto_id': nombre,
      'nombre': nombre,
      'region_nombre': region,
      'activo': activo,
    });

void main() {
  group('Chip del tipo de ausencia', () {
    test('texto y tono', () {
      expect(chipTipoAusencia('incapacidad'), (
        texto: 'Incapacidad',
        tono: TonoAusencia.azul,
      ));
      expect(chipTipoAusencia('permiso_con_goce'), (
        texto: 'Permiso con goce',
        tono: TonoAusencia.verde,
      ));
      expect(chipTipoAusencia('permiso_sin_goce'), (
        texto: 'Permiso sin goce',
        tono: TonoAusencia.naranja,
      ));
      expect(chipTipoAusencia('vacaciones'), (
        texto: 'Vacaciones',
        tono: TonoAusencia.morado,
      ));
    });

    test('colores en tema claro y oscuro', () {
      const est = ColoresEstado.claro;
      final claro = temaClaro().colorScheme;
      expect(coloresChipAusencia(TonoAusencia.azul, est, claro), (
        claro.primaryContainer,
        claro.onPrimaryContainer,
      ));
      expect(coloresChipAusencia(TonoAusencia.verde, est, claro), (
        est.okFondo,
        est.okTexto,
      ));
      expect(coloresChipAusencia(TonoAusencia.naranja, est, claro), (
        est.tardeFondo,
        est.tardeTexto,
      ));
      expect(coloresChipAusencia(TonoAusencia.morado, est, claro), moradoClaro);
      expect(
        coloresChipAusencia(
          TonoAusencia.morado,
          ColoresEstado.oscuro,
          temaOscuro().colorScheme,
        ),
        moradoOscuro,
      );
    });

    testWidgets('el chip de vacaciones se pinta morado', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: temaClaro(),
          home: const Scaffold(body: ChipTipoAusencia(tipo: 'vacaciones')),
        ),
      );
      final chip = tester.widget<Chip>(find.byType(Chip));
      expect(chip.backgroundColor, moradoClaro.$1);
      expect(find.text('Vacaciones'), findsOneWidget);
    });
  });

  group('Efecto en planilla', () {
    test('por tipo', () {
      const sinDescuento =
          'No se descuenta. El guardia no aparece como faltista.';
      expect(efectoEnPlanilla('incapacidad'), sinDescuento);
      expect(efectoEnPlanilla('permiso_con_goce'), sinDescuento);
      expect(efectoEnPlanilla('vacaciones'), sinDescuento);
      expect(
        efectoEnPlanilla('permiso_sin_goce'),
        'Cada día programado se cuenta como día de descuento, salvo que el '
        'guardia haya trabajado ese día.',
      );
    });
  });

  group('Días y fechas', () {
    test('conteo con desde y hasta incluidos', () {
      expect(diasDeAusencia('2026-12-02', '2026-12-02'), 1);
      expect(diasDeAusencia('2026-12-02', '2026-12-06'), 5);
      expect(diasDeAusencia('2026-12-30', '2027-01-02'), 4);
      expect(diasDeAusencia('2028-02-28', '2028-03-01'), 3); // bisiesto
      expect(textoDias(1), '1 día');
      expect(textoDias(5), '5 días');
      expect(
        resumenAusencia('2026-12-02', '2026-12-06'),
        '5 días, del 02/12/2026 al 06/12/2026',
      );
    });

    test('hasta no antes de desde y máximo 180 días', () {
      expect(validarFechasAusencia('2026-12-02', '2026-12-02'), isNull);
      expect(validarFechasAusencia('2026-12-05', '2026-12-02'), isNotNull);
      // 180 días exactos: 2026-01-01 al 2026-06-29.
      expect(validarFechasAusencia('2026-01-01', '2026-06-29'), isNull);
      expect(validarFechasAusencia('2026-01-01', '2026-06-30'), isNotNull);
    });

    test('motivo de 5 a 500 caracteres', () {
      expect(validarMotivoAusencia('abcd'), isNotNull);
      expect(validarMotivoAusencia('  abcde  '), isNull);
      expect(validarMotivoAusencia('a' * 500), isNull);
      expect(validarMotivoAusencia('a' * 501), isNotNull);
      expect(contadorMotivo(' hola '), '4 / 500');
    });
  });

  group('Supervisor', () {
    test('"Incapacidad hasta DD/MM"', () {
      expect(
        textoJustificado('incapacidad', '2026-12-05'),
        'Incapacidad hasta 05/12',
      );
      expect(
        textoJustificado('vacaciones', '2027-01-10'),
        'Vacaciones hasta 10/01',
      );
      expect(textoJustificado('permiso_sin_goce', null), 'Permiso sin goce');
      final a = AusenciaPuesto.desdeFila({
        'guardia_id': 'g1',
        'tipo': 'permiso_con_goce',
        'hasta': '2026-12-31',
      });
      expect(a.texto, 'Permiso con goce hasta 31/12');
      expect(textoNoHaceFaltaMarcar, 'Justificado: no hace falta marcarlo');
    });
  });

  group('Formulario de puesto', () {
    test('nombre de 3 a 80', () {
      expect(validarNombrePuesto('ab'), isNotNull);
      expect(validarNombrePuesto('  abc '), isNull);
      expect(validarNombrePuesto('a' * 80), isNull);
      expect(validarNombrePuesto('a' * 81), isNotNull);
    });

    test('radio 10 a 500, tiempo 1 a 240, dotación 0 a 500', () {
      expect(validarRadio('9'), isNotNull);
      expect(validarRadio('10'), isNull);
      expect(validarRadio('500'), isNull);
      expect(validarRadio('501'), isNotNull);
      expect(validarRadio('x'), isNotNull);
      expect(validarTiempoMinimo('0'), isNotNull);
      expect(validarTiempoMinimo('1'), isNull);
      expect(validarTiempoMinimo('240'), isNull);
      expect(validarTiempoMinimo('241'), isNotNull);
      expect(validarDotacionPuesto('0'), isNull);
      expect(validarDotacionPuesto('500'), isNull);
      expect(validarDotacionPuesto('501'), isNotNull);
      expect(validarDotacionPuesto('-1'), isNotNull);
    });

    test('latitud y longitud', () {
      expect(validarLatitud('14.0723'), isNull);
      expect(validarLatitud('14,0723'), isNull);
      expect(validarLatitud('-90'), isNull);
      expect(validarLatitud('90.1'), isNotNull);
      expect(validarLatitud(''), isNotNull);
      expect(validarLatitud('abc'), isNotNull);
      expect(validarLongitud('-87.1921'), isNull);
      expect(validarLongitud('180'), isNull);
      expect(validarLongitud('-180.5'), isNotNull);
      expect(leerCoordenada(' -87,5 '), -87.5);
    });
  });

  group('QR del puesto y lista', () {
    test('usa el texto de puesto_qr tal cual', () {
      expect(contenidoQrPuesto('SGS-P:ab12 CD'), 'SGS-P:ab12 CD');
      expect(contenidoQrPuesto('  x  '), '  x  ');
      expect(contenidoQrPuesto(''), isNull);
      expect(contenidoQrPuesto(null), isNull);
    });

    test('agrupar por región y ocultar inactivos', () {
      final l = [
        pa('Zeta', 'Sur'),
        pa('Alfa', 'Sur'),
        pa('Banco', 'Norte'),
        pa('Viejo', 'Norte', activo: false),
      ];
      final g = agruparPorRegion(l);
      expect([for (final x in g) x.region], ['Norte', 'Sur']);
      expect([for (final p in g[1].puestos) p.nombre], ['Alfa', 'Zeta']);
      expect(g[0].puestos.length, 1);
      expect(agruparPorRegion(l, mostrarInactivos: true)[0].puestos.length, 2);
    });

    test('justificados en dotación', () {
      final p = DotacionPuesto.desdeFila({'justificados': 2});
      expect(p.justificados, 2);
      expect(DotacionPuesto.desdeFila({}).justificados, 0);
      expect(textoJustificados(1), '1 justificado');
      expect(textoJustificados(3), '3 justificados');
      expect(totalJustificados([p, p]), 4);
    });
  });
}
