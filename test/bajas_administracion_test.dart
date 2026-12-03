import 'package:excel/excel.dart' as xl;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sgs_controlador_360/core/tema.dart';
import 'package:sgs_controlador_360/features/administracion/planilla_detalle_service.dart';
import 'package:sgs_controlador_360/features/administracion/planilla_exportar.dart';
import 'package:sgs_controlador_360/features/ausencias/ausencias_service.dart';
import 'package:sgs_controlador_360/features/ausencias/ausencias_widgets.dart';
import 'package:sgs_controlador_360/features/auth/auth_service.dart';
import 'package:sgs_controlador_360/features/bajas/bajas_service.dart';
import 'package:sgs_controlador_360/features/monitoreo/alertas_tab.dart';
import 'package:sgs_controlador_360/features/monitoreo/monitoreo_service.dart';
import 'package:sgs_controlador_360/features/reportes_ausencia/reportes_ausencia_service.dart';
import 'package:sgs_controlador_360/features/reportes_ausencia/reportes_ausencia_widgets.dart';

const hoy = '2026-12-02';

DatosReporte incapacidad({
  String clinica = 'Clínica Santa Fe',
  bool privada = true,
  String referencia = 'REF-123',
  String desde = hoy,
  String hasta = '2026-12-05',
  bool foto = true,
}) => DatosReporte(
  tipo: 'incapacidad',
  clinica: clinica,
  clinicaPrivada: privada,
  referencia: referencia,
  desde: desde,
  hasta: hasta,
  tieneFoto: foto,
);

DatosReporte fallecimiento({
  String? parentesco = 'madre',
  String nombre = 'María López Pérez',
  String dni = '0801199012345',
  String desde = hoy,
  String hasta = '2026-12-04',
}) => DatosReporte(
  tipo: 'fallecimiento_familiar',
  parentesco: parentesco,
  fallecidoNombre: nombre,
  fallecidoDni: dni,
  desde: desde,
  hasta: hasta,
);

FilaPlanilla fp(
  String nombre,
  String region,
  String puesto, {
  int prog = 15,
  int just = 0,
  int desc = 0,
  double? salario = 400,
  bool baja = false,
  String? fechaBaja,
  String? tipoBaja,
  String? motivoBaja,
}) {
  final pagar = prog - desc;
  final bruto = (salario ?? 0) * prog;
  final descuento = (salario ?? 0) * desc;
  return FilaPlanilla(
    regionId: 'r-$region',
    regionNombre: region,
    puestoId: 'p-$puesto',
    puestoNombre: puesto,
    guardiaId: 'g-$nombre',
    codigoCarnet: 'C-$nombre',
    nombre: nombre,
    estado: baja ? 'baja' : 'activo',
    fechaBaja: fechaBaja,
    tipoBaja: tipoBaja,
    motivoBaja: motivoBaja,
    diasProgramados: prog,
    diasJustificados: just,
    diasDescuento: desc,
    diasAPagar: pagar,
    salarioDiario: salario,
    bruto: bruto,
    descuento: descuento,
    neto: bruto - descuento,
    sinSalario: salario == null,
  );
}

List<FilaPlanilla> planillaDePrueba() => [
  fp('Zoila', 'Norte', 'Banco', desc: 2),
  fp('Ana', 'Norte', 'Banco'),
  fp('Luis', 'Norte', 'Aduana', salario: null),
  fp(
    'Pedro',
    'Centro',
    'Hospital',
    prog: 6,
    desc: 3,
    baja: true,
    fechaBaja: '2026-12-05',
    tipoBaja: 'automatica_faltas',
  ),
];

void main() {
  group('Rol Administración', () {
    test('etiqueta', () {
      const p = Perfil(
        nombreCompleto: 'Adm',
        rol: 'administracion',
        regionId: null,
        activo: true,
      );
      expect(p.rolLegible, 'Administración');
    });
  });

  group('Formulario de reporte', () {
    test('incapacidad completa pasa', () {
      expect(validarReporte(incapacidad(), hoy: hoy), isEmpty);
    });

    test('clínica privada obligatoria', () {
      final e = validarReporte(incapacidad(privada: false), hoy: hoy);
      expect(e.keys, ['privada']);
      expect(e['privada'], avisoClinicaPrivada);
    });

    test('clínica y referencia médica de mínimo 3', () {
      final e = validarReporte(
        incapacidad(clinica: ' ab ', referencia: 'x'),
        hoy: hoy,
      );
      expect(e.keys, containsAll(['clinica', 'referencia']));
    });

    test('identidad de 13 dígitos solo números', () {
      expect(identidadValida('0801199012345'), isTrue);
      expect(identidadValida('080119901234'), isFalse); // 12
      expect(identidadValida('08011990123456'), isFalse); // 14
      expect(identidadValida('0801-1990-123'), isFalse);
      expect(identidadValida('080119901234a'), isFalse);
      expect(
        validarReporte(fallecimiento(dni: '0801 1990 12345'), hoy: hoy).keys,
        ['dni'],
      );
      expect(contadorIdentidad('0801'), '4 / 13');
    });

    test('parentesco y nombre del fallecido', () {
      expect(validarReporte(fallecimiento(), hoy: hoy), isEmpty);
      expect(validarReporte(fallecimiento(parentesco: null), hoy: hoy).keys, [
        'parentesco',
      ]);
      expect(
        validarReporte(fallecimiento(parentesco: 'Madre'), hoy: hoy).keys,
        ['parentesco'],
      );
      expect(validarReporte(fallecimiento(nombre: 'Ana'), hoy: hoy).keys, [
        'nombre',
      ]);
      expect(parentescos.length, 9);
      expect(nombreParentesco('conyuge'), 'Cónyuge');
    });

    test('rango de fechas', () {
      expect(
        validarFechasReporte('incapacidad', '2026-12-05', hoy, hoy: hoy),
        'La fecha "hasta" no puede ser antes de "desde".',
      );
      // 45 días atrás sí; 46 no.
      expect(
        validarFechasReporte('incapacidad', '2026-10-18', hoy, hoy: hoy),
        isNull,
      );
      expect(
        validarFechasReporte('incapacidad', '2026-10-17', hoy, hoy: hoy),
        isNotNull,
      );
    });

    test('duelo máximo 10 días e incapacidad máximo 90', () {
      expect(
        validarFechasReporte(
          'fallecimiento_familiar',
          hoy,
          '2026-12-11',
          hoy: hoy,
        ),
        isNull,
      );
      expect(
        validarFechasReporte(
          'fallecimiento_familiar',
          hoy,
          '2026-12-12',
          hoy: hoy,
        ),
        'El duelo puede ser de máximo 10 días.',
      );
      expect(
        validarFechasReporte('incapacidad', hoy, '2027-03-01', hoy: hoy),
        isNull,
      ); // 90 días
      expect(
        validarFechasReporte('incapacidad', hoy, '2027-03-02', hoy: hoy),
        'La incapacidad puede ser de máximo 90 días.',
      );
    });

    test('foto obligatoria', () {
      expect(validarReporte(incapacidad(foto: false), hoy: hoy).keys, ['foto']);
    });

    test('ruta del documento y nota de RRHH', () {
      expect(rutaDocumento('emp1', 'abc'), 'emp1/abc.jpg');
      expect(validarNota('ok'), isNotNull);
      expect(validarNota('Clínica confirmada'), isNull);
    });
  });

  group('Chips', () {
    test('estado del reporte', () {
      expect(chipEstadoReporte('pendiente'), (
        texto: 'Pendiente',
        tono: TonoEstadoReporte.azul,
      ));
      expect(chipEstadoReporte('verificado'), (
        texto: 'Verificado',
        tono: TonoEstadoReporte.verde,
      ));
      expect(chipEstadoReporte('rechazado'), (
        texto: 'Rechazado',
        tono: TonoEstadoReporte.rojo,
      ));
      const est = ColoresEstado.claro;
      final esquema = temaClaro().colorScheme;
      expect(coloresEstadoReporte(TonoEstadoReporte.rojo, est, esquema), (
        est.alertaFondo,
        est.alertaTexto,
      ));
      expect(coloresEstadoReporte(TonoEstadoReporte.verde, est, esquema), (
        est.okFondo,
        est.okTexto,
      ));
    });

    test('tipo de ausencia con Duelo en gris oscuro', () {
      expect(tiposAusencia, contains('duelo'));
      expect(chipTipoAusencia('duelo'), (
        texto: 'Duelo',
        tono: TonoAusencia.grisOscuro,
      ));
      expect(chipTipoAusencia('incapacidad').tono, TonoAusencia.azul);
      expect(chipTipoAusencia('vacaciones').tono, TonoAusencia.morado);
      expect(
        coloresChipAusencia(
          TonoAusencia.grisOscuro,
          ColoresEstado.claro,
          temaClaro().colorScheme,
        ),
        grisDueloClaro,
      );
      expect(
        efectoEnPlanilla('duelo'),
        'No se descuenta. El guardia no aparece como faltista.',
      );
      expect(validarFechasAusencia(hoy, '2026-12-11', tipo: 'duelo'), isNull);
      expect(
        validarFechasAusencia(hoy, '2026-12-12', tipo: 'duelo'),
        isNotNull,
      );
      expect(validarFechasAusencia(hoy, '2026-12-12'), isNull);
    });

    testWidgets('chip de fallecimiento usa el gris de Duelo', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: temaClaro(),
          home: const Scaffold(body: ChipTipoReporte('fallecimiento_familiar')),
        ),
      );
      final chip = tester.widget<Chip>(find.byType(Chip));
      expect(chip.backgroundColor, grisDueloClaro.$1);
      expect(find.text('Fallecimiento de familiar'), findsOneWidget);
    });

    test('resultado de verificar', () {
      expect(resultadoResolucion('aprobado').guardiaDeBaja, isFalse);
      expect(resultadoResolucion('aprobado_guardia_de_baja'), (
        mensaje: 'Reporte verificado. El guardia está dado de baja.',
        aprobado: true,
        guardiaDeBaja: true,
      ));
      expect(
        resultadoResolucion('rechazado_guardia_de_baja').aprobado,
        isFalse,
      );
      expect(
        resultadoResolucion('rechazado_guardia_de_baja').guardiaDeBaja,
        isTrue,
      );
    });
  });

  group('Bajas', () {
    test('"pagar hasta DD/MM"', () {
      expect(textoPagarHasta('2026-12-05'), 'pagar hasta 05/12');
      expect(textoPagarHasta('2027-01-31'), 'pagar hasta 31/01');
    });

    test('motivo corto', () {
      expect(motivoCortoBaja('automatica_faltas', null), '3 faltas seguidas');
      expect(motivoCortoBaja('manual', '  Renuncia  '), 'Renuncia');
      expect(motivoCortoBaja('manual', null), 'Baja manual');
      final largo = motivoCortoBaja(
        'manual',
        'Abandono del puesto durante el turno de la noche sin aviso',
      );
      expect(largo.length, lessThanOrEqualTo(30));
      expect(largo.endsWith('…'), isTrue);
    });

    test('textos y permisos', () {
      expect(textoBajasRevisadas(0), 'No hubo guardias para dar de baja.');
      expect(textoBajasRevisadas(1), 'Se dio de baja 1 guardia.');
      expect(textoBajasRevisadas(3), 'Se dieron de baja 3 guardias.');
      expect(puedeReactivar('rrhh'), isTrue);
      expect(puedeReactivar('jefe_operaciones'), isTrue);
      expect(puedeReactivar('administracion'), isFalse);
      expect(puedeReactivar('monitoreo'), isFalse);
      expect(puedeRevisarBajas('administracion'), isTrue);
      expect(puedeRevisarBajas('gerencia'), isFalse);
      expect(mesEnCurso(DateTime.utc(2026, 12, 2, 12)), (
        desde: '2026-12-01',
        hasta: '2026-12-02',
      ));
    });

    test('fila de baja con días faltados ordenados', () {
      final b = Baja.desdeFila({
        'baja_id': 'b1',
        'guardia_id': 'g1',
        'nombre_completo': 'Pedro',
        'fecha': '2026-12-05',
        'tipo': 'automatica_faltas',
        'dias_faltados': ['2026-12-04', '2026-12-01', '2026-12-03'],
      });
      expect(b.diasFaltados, ['2026-12-01', '2026-12-03', '2026-12-04']);
      expect(b.motivoCorto, '3 faltas seguidas');
      expect(b.regionNombre, 'Sin región');
    });

    test('estado en la planilla', () {
      final f = planillaDePrueba().last;
      expect(f.estadoTexto, 'Baja · pagar hasta 05/12 · 3 faltas seguidas');
      expect(planillaDePrueba().first.estadoTexto, 'Activo');
    });
  });

  group('Planilla por región', () {
    test('agrupa por región y puesto con subtotales y total', () {
      final p = agruparPlanilla(planillaDePrueba());
      expect([for (final r in p.regiones) r.nombre], ['Centro', 'Norte']);
      final norte = p.regiones[1];
      expect([for (final x in norte.puestos) x.nombre], ['Aduana', 'Banco']);
      final banco = norte.puestos[1];
      expect([for (final f in banco.filas) f.nombre], ['Ana', 'Zoila']);
      expect(banco.totales.guardias, 2);
      expect(banco.totales.diasAPagar, 28);
      expect(banco.totales.neto, 11200);
      expect(norte.totales.guardias, 3);
      expect(norte.totales.sinSalario, 1);
      expect(norte.totales.diasAPagar, 43);
      expect(p.total.guardias, 4);
      expect(p.total.bajas, 1);
      expect(p.total.diasAPagar, 46);
      expect(p.total.diasDescuento, 5);
      expect(p.total.neto, 11200 + 1200);
    });

    test('filas del Excel de una región', () {
      final norte = agruparPlanilla(planillaDePrueba()).regiones[1];
      final filas = filasHojaRegion(norte);
      expect(filas.first.tipo, TipoFilaExcel.encabezado);
      expect(filas.first.celdas, columnasPlanilla);
      expect(
        [for (final f in filas) f.tipo],
        [
          TipoFilaExcel.encabezado,
          TipoFilaExcel.puesto,
          TipoFilaExcel.guardia,
          TipoFilaExcel.subtotal,
          TipoFilaExcel.puesto,
          TipoFilaExcel.guardia,
          TipoFilaExcel.guardia,
          TipoFilaExcel.subtotal,
          TipoFilaExcel.total,
        ],
      );
      expect(filas[1].celdas[1], 'Puesto: Aduana');
      expect(filas[2].celdas[7], 'Sin salario');
      expect(filas[7].celdas, [
        '',
        'Subtotal Banco',
        '2 guardias',
        30,
        0,
        2,
        28,
        null,
        12000.0,
        800.0,
        11200.0,
        '',
      ]);
      expect(filas.last.celdas[1], 'Total Norte');
      expect(filas.last.celdas[6], 43);
      for (final f in filas) {
        if (f.tipo != TipoFilaExcel.puesto) {
          expect(f.celdas.length, columnasPlanilla.length);
        }
      }
    });

    test('fila de baja resaltada en el Excel', () {
      final centro = agruparPlanilla(planillaDePrueba()).regiones[0];
      final filas = filasHojaRegion(centro);
      expect(filas[2].tipo, TipoFilaExcel.guardiaBaja);
      expect(
        filas[2].celdas[2],
        'Baja · pagar hasta 05/12 · 3 faltas seguidas',
      );
    });

    test('hoja Resumen', () {
      final p = agruparPlanilla(planillaDePrueba());
      final filas = filasHojaResumen(p);
      expect(filas.first.celdas, columnasResumen);
      expect(filas[1].celdas.first, 'Centro');
      expect(filas[2].celdas.first, 'Norte');
      expect(filas.last.tipo, TipoFilaExcel.total);
      expect(filas.last.celdas, [
        'Total general',
        4,
        1,
        51,
        0,
        5,
        46,
        p.total.bruto,
        p.total.descuento,
        p.total.neto,
      ]);
    });

    test('nombres de hoja válidos y sin repetir', () {
      final usados = <String>{};
      expect(nombreHojaExcel('Norte', usados), 'Norte');
      expect(nombreHojaExcel('Norte', usados), 'Norte (2)');
      expect(nombreHojaExcel('Resumen', usados), 'Resumen (2)');
      expect(nombreHojaExcel('A/B: [C]', usados), 'A B   C');
      final largo = nombreHojaExcel('x' * 40, usados);
      expect(largo.length, 31);
    });

    test('el .xlsx trae Resumen y una hoja por región', () {
      final bytes = excelPlanilla(agruparPlanilla(planillaDePrueba()));
      final libro = xl.Excel.decodeBytes(bytes);
      expect(libro.tables.keys, containsAll(['Resumen', 'Centro', 'Norte']));
      expect(libro.tables.keys, isNot(contains('Sheet1')));
      final resumen = libro.tables['Resumen']!;
      expect(resumen.rows.first.first?.value.toString(), 'Región');
      expect(resumen.rows.last.first?.value.toString(), 'Total general');
    });
  });

  group('Alertas nuevas', () {
    test('nombre, texto y color', () {
      expect(
        tiposAlerta,
        containsAll([
          'baja_automatica',
          'guardia_riesgo_baja',
          'reporte_ausencia',
        ]),
      );
      expect(nombreTipoAlerta('baja_automatica'), 'Baja automática');
      expect(nombreTipoAlerta('guardia_riesgo_baja'), 'Riesgo de baja');
      expect(nombreTipoAlerta('reporte_ausencia'), 'Reporte de ausencia');
      expect(
        descripcionTipoAlerta('guardia_riesgo_baja'),
        'Lleva 2 días seguidos de falta.',
      );
      expect(
        descripcionTipoAlerta('reporte_ausencia'),
        'Pendiente de verificar por RRHH.',
      );
      expect(descripcionTipoAlerta('baja_automatica'), isNotEmpty);
      expect(descripcionTipoAlerta('guardia_tarde'), isEmpty);
      expect(tonoAlerta('baja_automatica'), TonoAlerta.rojo);
      expect(tonoAlerta('guardia_riesgo_baja'), TonoAlerta.naranja);
      expect(tonoAlerta('reporte_ausencia'), TonoAlerta.azul);
      expect(tonoAlerta('novedad_grave'), TonoAlerta.rojo);
    });

    test('cada alerta nueva tiene ícono propio', () {
      for (final t in [
        'baja_automatica',
        'guardia_riesgo_baja',
        'reporte_ausencia',
      ]) {
        final icono = iconoTipoAlerta(t);
        expect(icono, isNot(Icons.notifications_outlined), reason: t);
        for (final otro in tiposAlerta.where((x) => x != t)) {
          expect(iconoTipoAlerta(otro), isNot(icono), reason: '$t vs $otro');
        }
      }
    });

    test('avisos de reglas', () {
      expect(
        avisoTerceraFalta,
        'Si es la tercera falta seguida sin justificar, el sistema dará de '
        'baja al guardia. Si tiene incapacidad o fallecimiento de familiar, '
        'repórtalo antes.',
      );
      expect(
        avisoReportePendiente,
        'RRHH verificará este reporte. Mientras tanto el guardia no será '
        'dado de baja.',
      );
      expect(reglasBajaAutomatica.length, 4);
    });
  });
}
