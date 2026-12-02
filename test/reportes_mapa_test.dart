import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sgs_controlador_360/core/tema.dart';
import 'package:sgs_controlador_360/features/faltas/faltas_pdf.dart';
import 'package:sgs_controlador_360/features/faltas/faltas_service.dart';
import 'package:sgs_controlador_360/features/mapa/mapa_service.dart';
import 'package:sgs_controlador_360/features/monitoreo/alertas_tab.dart';
import 'package:sgs_controlador_360/features/monitoreo/monitoreo_service.dart';
import 'package:sgs_controlador_360/features/reportes/reportes_service.dart';
import 'package:sgs_controlador_360/features/reportes/reportes_widgets.dart';

Faltante f(String puesto, int faltan) => Faltante.desdeFila({
  'puesto_id': puesto,
  'puesto_nombre': puesto,
  'programados': 4,
  'faltan': faltan,
  'mensaje': 'En el puesto $puesto faltan $faltan guardias',
});

PuestoMapa puesto(double? lat, double? lng) => PuestoMapa.desdeFila({
  'puesto_id': 'p',
  'nombre': 'P',
  'latitud': lat,
  'longitud': lng,
  'radio_metros': 100,
  'sin_visita': true,
});

UbicacionPersona persona(double? lat, double? lng) =>
    UbicacionPersona.desdeFila({
      'usuario_id': 'u',
      'nombre': 'Ana López',
      'rol': 'supervisor',
      'latitud': lat,
      'longitud': lng,
      'origen': 'visita',
    });

void main() {
  group('Texto de WhatsApp de faltantes', () {
    test('título, una línea por puesto (de más a menos) y total', () {
      final texto = textoWhatsappFaltantes('2026-12-02', [
        f('Bodega', 1),
        f('Banco', 0),
        f('Plaza', 3),
      ]);
      expect(
        texto,
        'Faltantes SGS - 02/12/2026\n'
        '\n'
        'En el puesto Plaza faltan 3 guardias\n'
        'En el puesto Bodega faltan 1 guardias\n'
        '\n'
        'Total: 4 guardias faltan',
      );
    });

    test('usa el mensaje del servidor tal cual', () {
      final x = Faltante.desdeFila({
        'puesto_nombre': 'Z',
        'faltan': 2,
        'mensaje': 'Mensaje propio del servidor',
      });
      expect(
        textoWhatsappFaltantes('2026-01-05', [x]),
        contains('Mensaje propio del servidor'),
      );
    });

    test('un solo faltante y ninguno', () {
      expect(
        textoWhatsappFaltantes('2026-12-02', [f('A', 1)]),
        endsWith('Total: 1 guardia falta'),
      );
      expect(
        textoWhatsappFaltantes('2026-12-02', [f('A', 0)]),
        'Faltantes SGS - 02/12/2026\n\nNo faltan guardias.',
      );
      expect(totalFaltantes([f('A', 2), f('B', 0), f('C', 5)]), 7);
    });
  });

  group('Quincenas y rango de 31 días', () {
    test('primera quincena: 1 al 15', () {
      expect(primeraQuincena(2026, 12), (
        desde: '2026-12-01',
        hasta: '2026-12-15',
      ));
      expect(primeraQuincena(2027, 2), (
        desde: '2027-02-01',
        hasta: '2027-02-15',
      ));
    });

    test('segunda quincena: 16 al último día', () {
      expect(segundaQuincena(2026, 12), (
        desde: '2026-12-16',
        hasta: '2026-12-31',
      ));
      expect(segundaQuincena(2026, 11), (
        desde: '2026-11-16',
        hasta: '2026-11-30',
      ));
      expect(segundaQuincena(2026, 4), (
        desde: '2026-04-16',
        hasta: '2026-04-30',
      ));
      expect(segundaQuincena(2027, 2), (
        desde: '2027-02-16',
        hasta: '2027-02-28',
      ));
      expect(segundaQuincena(2028, 2), (
        desde: '2028-02-16',
        hasta: '2028-02-29',
      ));
      expect(segundaQuincena(2100, 2).hasta, '2100-02-28'); // no bisiesto
      expect(segundaQuincena(2000, 2).hasta, '2000-02-29'); // bisiesto
    });

    test('máximo 31 días', () {
      expect(validarRango31('2026-12-01', '2026-12-31'), isNull); // 31
      expect(validarRango31('2026-11-30', '2026-12-31'), isNotNull); // 32
      expect(validarRango31('2027-02-01', '2027-03-03'), isNull); // 31
      expect(validarRango31('2026-12-02', '2026-12-02'), isNull);
      expect(validarRango31('2026-12-10', '2026-12-01'), isNotNull);
      expect(diasEntre('2026-12-01', '2026-12-31'), 31);
    });
  });

  group('Mapa', () {
    test('color del círculo según sin_visita', () {
      const est = ColoresEstado.claro;
      final rojo = colorCirculoPuesto(true, est);
      final verde = colorCirculoPuesto(false, est);
      expect(rojo.borde, est.alerta);
      expect(verde.borde, est.ok);
      expect(rojo.relleno, est.alerta.withValues(alpha: 0.25));
      expect(verde.relleno, est.ok.withValues(alpha: 0.25));
    });

    test('"hace X min" / "hace X h"', () {
      final ahora = DateTime.utc(2026, 12, 2, 18, 0);
      DateTime antes(int min) => ahora.subtract(Duration(minutes: min));
      expect(textoHace(antes(0), ahora), 'hace un momento');
      expect(textoHace(antes(1), ahora), 'hace 1 min');
      expect(textoHace(antes(45), ahora), 'hace 45 min');
      expect(textoHace(antes(59), ahora), 'hace 59 min');
      expect(textoHace(antes(60), ahora), 'hace 1 h');
      expect(textoHace(antes(135), ahora), 'hace 2 h 15 min');
      expect(textoHace(antes(180), ahora), 'hace 3 h');
      // Reloj del teléfono atrasado respecto del servidor.
      expect(
        textoHace(ahora.add(const Duration(minutes: 3)), ahora),
        'hace un momento',
      );
    });

    test('nombre corto y origen', () {
      expect(nombreCorto('Ana María López'), 'Ana M.');
      expect(nombreCorto('  Luis  '), 'Luis');
      expect(nombreCorto(''), '?');
      expect(textoOrigen('visita'), 'Visita');
      expect(textoOrigen('ronda'), 'Ronda');
    });

    test('encuadre: personas, si no hay, puestos', () {
      expect(
        puntosParaEncuadre(
          [persona(14, -87), persona(null, null)],
          [puesto(15, -88)],
        ).length,
        1,
      );
      expect(
        puntosParaEncuadre(
          [persona(null, null)],
          [puesto(15, -88), puesto(16, -86)],
        ).length,
        2,
      );
      expect(puntosParaEncuadre([], [puesto(null, null)]), isEmpty);
    });
  });

  group('Reportes', () {
    test('contador de caracteres', () {
      expect(contadorCaracteres(''), (
        texto: '0 / 1000',
        valido: false,
        largo: 0,
      ));
      expect(contadorCaracteres('hola'), (
        texto: '4 / 1000',
        valido: false,
        largo: 4,
      ));
      expect(contadorCaracteres('  hola!  '), (
        texto: '5 / 1000',
        valido: true,
        largo: 5,
      ));
      expect(contadorCaracteres('a' * 1000).valido, isTrue);
      expect(contadorCaracteres('a' * 1001), (
        texto: '1001 / 1000',
        valido: false,
        largo: 1001,
      ));
      expect(validarTextoReporte('abc'), isNotNull);
      expect(validarTextoReporte('abcde'), isNull);
      expect(validarTextoReporte('a' * 1001), isNotNull);
    });

    test('chips de tipo', () {
      expect(chipTipoReporte('novedad'), (
        texto: 'Novedad',
        tono: TonoReporte.azul,
      ));
      expect(chipTipoReporte('incidente'), (
        texto: 'Incidente',
        tono: TonoReporte.rojo,
      ));
      expect(chipTipoReporte('observacion'), (
        texto: 'Observación',
        tono: TonoReporte.gris,
      ));
      const est = ColoresEstado.claro;
      final esquema = temaClaro().colorScheme;
      expect(coloresChipReporte(TonoReporte.azul, est, esquema), (
        esquema.primaryContainer,
        esquema.onPrimaryContainer,
      ));
      expect(coloresChipReporte(TonoReporte.rojo, est, esquema), (
        est.alertaFondo,
        est.alertaTexto,
      ));
      expect(coloresChipReporte(TonoReporte.gris, est, esquema), (
        est.neutroFondo,
        est.neutroTexto,
      ));
    });

    testWidgets('el chip de incidente se pinta rojo', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: temaClaro(),
          home: const Scaffold(body: ChipTipoReporte(tipo: 'incidente')),
        ),
      );
      final chip = tester.widget<Chip>(find.byType(Chip));
      expect(chip.backgroundColor, ColoresEstado.claro.alertaFondo);
      expect(find.text('Incidente'), findsOneWidget);
    });

    test('filtros por tipo y por jefe', () {
      ReporteJefe r(String jefe, String tipo) => ReporteJefe.desdeFila({
        'id': '$jefe$tipo',
        'jefe_id': jefe,
        'jefe_nombre': jefe,
        'tipo': tipo,
        'texto': 'xxxxx',
      });
      final l = [r('b', 'novedad'), r('a', 'incidente'), r('b', 'incidente')];
      expect(filtrarReportes(l).length, 3);
      expect(filtrarReportes(l, tipos: {'incidente'}).length, 2);
      expect(filtrarReportes(l, tipos: {'incidente'}, jefeId: 'b').length, 1);
      expect([for (final j in jefesDeReportes(l)) j.id], ['a', 'b']);
    });

    test('alerta reporte_jefe con nombre, ícono propio y filtro', () {
      expect(tiposAlerta, contains('reporte_jefe'));
      expect(nombreTipoAlerta('reporte_jefe'), 'Reporte de jefe');
      expect(esAlertaRoja('reporte_jefe'), isTrue);
      expect(esAlertaDeJefe('reporte_jefe'), isTrue);
      final icono = iconoTipoAlerta('reporte_jefe');
      expect(icono, isNot(Icons.notifications_outlined));
      for (final t in tiposAlerta.where((t) => t != 'reporte_jefe')) {
        expect(iconoTipoAlerta(t), isNot(icono), reason: t);
      }
    });
  });

  group('Faltas del período', () {
    final lista = [
      FaltaPeriodo.desdeFila({
        'guardia_id': 'g1',
        'codigo_carnet': 'SGS-001',
        'nombre_completo': 'José Núñez',
        'puesto_nombre': 'Bodega',
        'dias_programados': 15,
        'ausencias': 2,
        'salidas_anticipadas': 1,
        'tardanzas_no_compensadas': 1,
        'dias_descuento': 2.5,
      }),
    ];

    test('texto para compartir', () {
      final t = textoCompartirFaltas('2026-12-01', '2026-12-15', lista);
      expect(
        t,
        startsWith('Faltas del período SGS - 01/12/2026 al 15/12/2026'),
      );
      expect(t, contains('José Núñez (SGS-001) - Bodega: 2.5 día(s)'));
      expect(t, endsWith('Total: 1 guardia(s)'));
    });

    test('el PDF se genera', () async {
      final bytes = await pdfFaltasPeriodo(
        desde: '2026-12-01',
        hasta: '2026-12-15',
        lista: lista,
        generado: DateTime.utc(2026, 12, 2, 18),
      );
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(soloLatin1('a–b ✓ ñ'), 'a-b ? ñ');
    });
  });
}
