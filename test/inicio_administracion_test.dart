// Paso 17b: Inicio de Administración, modales con tabla, ficha del guardia,
// planilla (Observaciones) y formulario de expediente (banco y tipo de
// puesto).
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sgs_controlador_360/core/modal_tabla.dart';
import 'package:sgs_controlador_360/core/tabla.dart';
import 'package:sgs_controlador_360/core/tema.dart';
import 'package:sgs_controlador_360/features/administracion/ficha_guardia.dart';
import 'package:sgs_controlador_360/features/administracion/inicio_admin_datos.dart';
import 'package:sgs_controlador_360/features/administracion/inicio_admin_page.dart';
import 'package:sgs_controlador_360/features/administracion/inicio_admin_service.dart';
import 'package:sgs_controlador_360/features/administracion/planilla_detalle_service.dart';
import 'package:sgs_controlador_360/features/ausencias/ausencias_service.dart';
import 'package:sgs_controlador_360/features/bajas/bajas_service.dart';
import 'package:sgs_controlador_360/features/expedientes/expedientes_modelos.dart';
import 'package:sgs_controlador_360/features/faltas/faltas_service.dart';

FilaPlanilla fila(
  String id,
  String nombre, {
  String region = 'Norte',
  String? regionId = 'r-norte',
  String puesto = 'Banco',
  bool baja = false,
  double? salario = 400,
  int desc = 0,
  int just = 0,
  double neto = 4000,
}) => FilaPlanilla(
  guardiaId: id,
  nombre: nombre,
  codigoCarnet: 'C-$id',
  regionId: regionId,
  regionNombre: region,
  puestoNombre: puesto,
  estado: baja ? 'baja' : 'activo',
  fechaBaja: baja ? '2026-12-02' : null,
  tipoBaja: baja ? 'manual' : null,
  motivoBaja: baja ? 'Renuncia' : null,
  diasProgramados: 10,
  diasJustificados: just,
  diasDescuento: desc,
  diasAPagar: 10 - desc,
  salarioDiario: salario,
  sinSalario: salario == null,
  neto: neto,
);

Baja baja(String id, String nombre, {String region = 'Norte'}) => Baja(
  bajaId: 'b-$id',
  guardiaId: id,
  codigoCarnet: 'C-$id',
  nombre: nombre,
  puestoNombre: 'Banco',
  regionId: region == 'Norte' ? 'r-norte' : 'r-centro',
  regionNombre: region,
  fecha: '2026-12-02',
  tipo: 'manual',
  motivo: 'Renuncia',
);

FaltaPeriodo falta(String id, String nombre, {int ausencias = 2}) =>
    FaltaPeriodo(
      guardiaId: id,
      codigoCarnet: 'C-$id',
      nombre: nombre,
      puestoNombre: 'Banco',
      diasProgramados: 10,
      ausencias: ausencias,
      salidasAnticipadas: 1,
      tardanzasNoCompensadas: 0,
      diasDescuento: ausencias + 0.5,
    );

Ausencia ausencia(
  String id, {
  required String desde,
  required String hasta,
  bool anulada = false,
}) => Ausencia(
  id: 'a-$id-$desde',
  guardiaId: id,
  codigoCarnet: 'C-$id',
  nombre: 'Guardia $id',
  tipo: 'incapacidad',
  desde: desde,
  hasta: hasta,
  motivo: 'Gripe fuerte',
  creadoEn: null,
  anulada: anulada,
  motivoAnulacion: null,
);

DatosInicio datosDePrueba() => DatosInicio(
  hoy: '2026-12-03',
  desde: '2026-12-01',
  hasta: '2026-12-15',
  planilla: [
    fila('g1', 'Ana Núñez', neto: 4000),
    fila('g2', 'Luis Paz', salario: null, neto: 0, desc: 2),
    fila(
      'g3',
      'Pedro Ruiz',
      region: 'Centro',
      regionId: 'r-centro',
      puesto: 'Hospital',
      baja: true,
      neto: 800,
    ),
  ],
  bajas: [baja('g3', 'Pedro Ruiz', region: 'Centro')],
  faltas: [falta('g2', 'Luis Paz')],
  ausencias: [ausencia('g1', desde: '2026-12-02', hasta: '2026-12-03')],
  faltantes: const [
    Faltante(
      puestoId: 'p1',
      puestoNombre: 'Banco',
      regionId: 'r-norte',
      regionNombre: 'Norte',
      programados: 3,
      faltan: 1,
      mensaje: '',
    ),
  ],
  alertas: const [
    AlertaDocumento(
      guardiaId: 'g1',
      guardiaNombre: 'Ana Núñez',
      tipoNombre: 'Penales',
      problema: 'vencido',
      dias: -3,
    ),
  ],
);

Future<void> conTamano(WidgetTester tester, Size tamano) async {
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  group('Período del Inicio', () {
    const hoy = '2026-12-03'; // jueves

    test('Hoy, Esta semana, Este mes y Quincena actual', () {
      expect(rangoDePeriodo(PeriodoInicio.hoy, hoy), (desde: hoy, hasta: hoy));
      expect(rangoDePeriodo(PeriodoInicio.semana, hoy), (
        desde: '2026-11-30',
        hasta: hoy,
      ));
      expect(rangoDePeriodo(PeriodoInicio.mes, hoy), (
        desde: '2026-12-01',
        hasta: hoy,
      ));
      expect(rangoDePeriodo(PeriodoInicio.quincena, hoy), (
        desde: '2026-12-01',
        hasta: '2026-12-15',
      ));
      expect(rangoDePeriodo(PeriodoInicio.quincena, '2026-12-20'), (
        desde: '2026-12-16',
        hasta: '2026-12-31',
      ));
    });

    test('Rango elegido', () {
      expect(
        rangoDePeriodo(
          PeriodoInicio.rango,
          hoy,
          desde: '2026-11-10',
          hasta: '2026-11-20',
        ),
        (desde: '2026-11-10', hasta: '2026-11-20'),
      );
      expect(nombrePeriodo(PeriodoInicio.quincena), 'Quincena actual');
    });

    test('rangos que se cruzan con el período', () {
      expect(
        seCruza('2026-11-28', '2026-12-01', '2026-12-01', '2026-12-15'),
        isTrue,
      );
      expect(
        seCruza('2026-11-20', '2026-11-30', '2026-12-01', '2026-12-15'),
        isFalse,
      );
    });
  });

  group('Directorio y buscador global', () {
    test('la planilla manda sobre bajas y expedientes', () {
      final d = armarDirectorio(
        planilla: [fila('g1', 'Ana Núñez')],
        bajas: [baja('g3', 'Pedro Ruiz', region: 'Centro')],
        expedientes: const [
          ResumenExpediente(guardiaId: 'g1', nombre: 'Ana (exp)'),
          ResumenExpediente(
            guardiaId: 'g9',
            nombre: 'Sara Díaz',
            codigoCarnet: 'S-9',
            regionNombre: 'Sur',
          ),
        ],
      );
      expect(d['g1']!.nombre, 'Ana Núñez');
      expect(d['g3']!.deBaja, isTrue);
      expect(d['g3']!.estadoTexto, 'Baja el 02/12/2026 · Renuncia');
      expect(d['g9']!.regionNombre, 'Sur');
    });

    test('busca por nombre sin tildes o por carnet', () {
      final d = datosDePrueba().directorio.values;
      expect(buscarGuardias(d, 'nunez').single.nombre, 'Ana Núñez');
      expect(buscarGuardias(d, 'C-g2').single.nombre, 'Luis Paz');
      expect(buscarGuardias(d, ''), isEmpty);
      expect(buscarGuardias(d, 'a', limite: 1).length, 1);
    });
  });

  group('Resumen por región y tarjetas', () {
    test('activos, bajas, faltas, días de descuento y neto', () {
      final r = datosDePrueba().regiones;
      expect([for (final x in r) x.regionNombre], ['Centro', 'Norte']);
      final norte = r[1];
      expect(norte.activos, 2);
      expect(norte.faltas, 2);
      expect(norte.diasDescuento, 2);
      expect(norte.neto, 4000);
      final centro = r[0];
      expect(centro.activos, 0);
      expect(centro.bajas, 1);
      expect(centro.neto, 800);
    });

    test('ausencias y faltas del período', () {
      final d = datosDePrueba();
      final filas = filasAusenciasFaltas(
        desde: d.desde,
        hasta: d.hasta,
        faltas: d.faltas,
        ausencias: [
          ...d.ausencias,
          ausencia('g1', desde: '2026-11-01', hasta: '2026-11-02'),
          ausencia(
            'g1',
            desde: '2026-12-05',
            hasta: '2026-12-05',
            anulada: true,
          ),
        ],
        directorio: d.directorio,
      );
      expect(filas.length, 2);
      final f = filas.firstWhere((x) => !x.justificada);
      expect(f.tipo, 'Falta');
      expect(f.regionNombre, 'Norte');
      expect(f.motivo, '2 faltas · 1 salida anticipada');
      final a = filas.firstWhere((x) => x.justificada);
      expect(a.motivo, 'Gripe fuerte');
      expect(a.dias, 2);
    });

    test('sin salario, faltantes y documentos', () {
      final d = datosDePrueba();
      expect(d.sinSalarioFijado.single.nombre, 'Luis Paz');
      expect(d.activos.length, 2);
      expect(d.faltantesHoy, 1);
      expect(d.guardiasConPendientes.single.nombre, 'Ana Núñez');
      expect(d.totales.neto, 4800);
    });
  });

  group('Planilla', () {
    test('columna Observaciones', () {
      expect(columnasPlanilla.last, 'Observaciones');
      expect(
        fila('x', 'X', salario: null, desc: 2, just: 1).observaciones,
        'Sin salario fijado · 1 día justificado · 2 días de descuento',
      );
      expect(fila('x', 'X', baja: true).observaciones, 'Baja el 02/12/2026');
      expect(fila('x', 'X').observaciones, '');
    });

    test('Excel: cada fila de guardia trae sus observaciones', () {
      final r = agruparPlanilla([fila('x', 'X', desc: 1)]).regiones.single;
      final filas = filasHojaRegion(r);
      expect(filas[2].celdas.last, '1 día de descuento');
      for (final f in filas.where((f) => f.tipo != TipoFilaExcel.puesto)) {
        expect(f.celdas.length, columnasPlanilla.length);
      }
    });
  });

  group('Expediente: banco y tipo de puesto', () {
    test('banco según las cuentas guardadas', () {
      expect(bancoDe('123456', null), BancoPago.bac);
      expect(bancoDe(null, '654321'), BancoPago.ficohsa);
      expect(bancoDe('123456', '654321'), BancoPago.ambos);
      expect(bancoDe('', ' '), BancoPago.sinCuenta);
      expect(
        [for (final b in BancoPago.values) nombreBanco(b)],
        ['BAC', 'Ficohsa', 'Ambos', 'Sin cuenta'],
      );
    });

    test('solo se piden las cuentas del banco elegido', () {
      expect(validarCuentasBanco(BancoPago.sinCuenta, '', ''), isEmpty);
      expect(validarCuentasBanco(BancoPago.bac, '', '')['bac'], isNotNull);
      expect(
        validarCuentasBanco(BancoPago.bac, '', '').containsKey('ficohsa'),
        isFalse,
      );
      final ambos = validarCuentasBanco(BancoPago.ambos, '1234567', '12a');
      expect(ambos.containsKey('bac'), isFalse);
      expect(ambos['ficohsa'], 'La cuenta solo puede tener números.');
    });

    test('tipo de puesto: lista fija y conserva un valor anterior', () {
      expect(opcionesTipoPuesto(null), tiposPuesto);
      expect(opcionesTipoPuesto('Fijo'), tiposPuesto);
      expect(opcionesTipoPuesto('Custodio').last, 'Custodio');
    });
  });

  group('Modales con tabla', () {
    test(
      'tamaño: hasta 1200 px y 85 % del alto; celular a pantalla completa',
      () {
        expect(tamanoModal(const Size(400, 800)), isNull);
        expect(tamanoModal(const Size(1920, 1000)), const Size(1200, 850));
        expect(tamanoModal(const Size(900, 700))!.width, 852);
      },
    );

    test(
      'exporta lo que se ve: números como números, sin columnas de botones',
      () {
        final columnas = [
          ColumnaTabla<FilaPlanilla>(titulo: 'Guardia', texto: (f) => f.nombre),
          ColumnaTabla<FilaPlanilla>(
            titulo: 'Neto',
            texto: (f) => 'L ${f.neto}',
            valor: (f) => f.neto,
            numerica: true,
          ),
          ColumnaTabla<FilaPlanilla>(
            titulo: '',
            texto: (_) => '',
            exportable: false,
          ),
        ];
        final c = celdasExportar([fila('x', 'X', neto: 12.5)], columnas);
        expect(c.single, ['X', 12.5]);
      },
    );

    testWidgets('primera columna fija al desplazar a la derecha', (
      tester,
    ) async {
      await conTamano(tester, const Size(600, 700));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TablaDatos<FilaPlanilla>(
              filas: [fila('x', 'Zoila Pérez')],
              exportarComo: 'prueba',
              columnas: [
                ColumnaTabla(titulo: 'Guardia', texto: (f) => f.nombre),
                for (var i = 0; i < 6; i++)
                  ColumnaTabla(
                    titulo: 'Col $i',
                    texto: (f) => 'v$i',
                    ancho: 200,
                  ),
              ],
            ),
          ),
        ),
      );
      expect(find.text('Exportar Excel'), findsOneWidget);
      expect(find.text('Exportar PDF'), findsOneWidget);
      expect(find.text('Zoila Pérez'), findsOneWidget);
      await tester.drag(find.text('v0'), const Offset(-400, 0));
      await tester.pumpAndSettle();
      // La copia fija sigue mostrando el nombre a la izquierda.
      expect(find.text('Zoila Pérez'), findsNWidgets(2));
      expect(tester.getTopLeft(find.text('Zoila Pérez').last).dx, lessThan(40));
    });

    testWidgets('modal: diálogo de 1200 px y Escape lo cierra', (tester) async {
      await conTamano(tester, const Size(1600, 1000));
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => mostrarModalTabla<FilaPlanilla>(
                  context,
                  titulo: 'Guardias',
                  filas: [fila('x', 'Zoila')],
                  exportarComo: 'guardias',
                  columnas: [
                    ColumnaTabla(titulo: 'Guardia', texto: (f) => f.nombre),
                  ],
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.byType(MarcoModal), findsOneWidget);
      expect(tester.getSize(find.byType(MarcoModal)).width, 1200);
      expect(tester.getSize(find.byType(MarcoModal)).height, 850);
      expect(find.text('Zoila'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(MarcoModal), findsNothing);
    });
  });

  group('Scrollbar con su ScrollController (web)', () {
    Future<void> tablaYRueda(
      WidgetTester tester,
      List<FilaPlanilla> filas,
    ) async {
      await conTamano(tester, const Size(700, 500));
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            scrollbarTheme: const ScrollbarThemeData(
              thumbVisibility: WidgetStatePropertyAll(true),
            ),
          ),
          home: Scaffold(
            body: TablaDatos<FilaPlanilla>(
              filas: filas,
              columnas: [
                ColumnaTabla(titulo: 'Guardia', texto: (f) => f.nombre),
                for (var i = 0; i < 5; i++)
                  ColumnaTabla(titulo: 'C$i', texto: (_) => 'v', ancho: 200),
              ],
            ),
          ),
        ),
      );
      final centro = tester.getCenter(find.byType(Card));
      final raton = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(raton.hover(centro));
      await tester.sendEventToBinding(raton.scroll(const Offset(0, 120)));
      await tester.sendEventToBinding(raton.scroll(const Offset(120, 0)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    testWidgets(
      'tabla vacía: sin error de ScrollPosition',
      (tester) => tablaYRueda(tester, const []),
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets(
      'tabla con filas: barras horizontal y vertical con su controlador',
      (tester) => tablaYRueda(tester, [
        for (var i = 0; i < 30; i++) fila('g$i', 'Guardia $i'),
      ]),
      variant: TargetPlatformVariant.desktop(),
    );
  });

  group('Pantalla Inicio', () {
    testWidgets('tarjetas con los números del período y modal de bajas', (
      tester,
    ) async {
      await conTamano(tester, const Size(1400, 1200));
      await tester.pumpWidget(
        MaterialApp(
          theme: temaClaro(),
          home: Scaffold(
            body: InicioAdminPage(datosIniciales: datosDePrueba()),
          ),
        ),
      );
      await tester.pump();
      for (final t in [
        'Neto a pagar',
        'Bajas del período',
        'Ausencias y faltas',
        'Faltantes de hoy',
        'Guardias activos',
        'Sin salario fijado',
        'Reportes por verificar',
        'Expedientes con pendientes',
      ]) {
        expect(find.text(t), findsAtLeastNWidgets(1), reason: t);
      }
      expect(find.text('Quincena actual'), findsOneWidget);
      expect(find.text('Resumen por región'), findsOneWidget);
      // Faltantes por puesto, sin nombres de guardias.
      expect(find.text('Banco: faltan 1'), findsOneWidget);

      await tester.tap(find.text('Bajas del período'));
      await tester.pumpAndSettle();
      final modal = find.byType(MarcoModal);
      expect(modal, findsOneWidget);
      expect(
        find.descendant(of: modal, matching: find.text('Pedro Ruiz')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: modal, matching: find.text('Exportar PDF')),
        findsOneWidget,
      );
    });
  });

  group('Ficha del guardia', () {
    testWidgets('aviso si RRHH aún no llena el expediente', (tester) async {
      await conTamano(tester, const Size(1300, 900));
      await tester.pumpWidget(
        MaterialApp(
          theme: temaClaro(),
          home: Scaffold(
            body: FichaGuardia(
              cargar: false,
              guardia: GuardiaInicio.dePlanilla(
                fila('g3', 'Pedro', baja: true),
              ),
              desde: '2026-12-01',
              hasta: '2026-12-15',
              planilla: fila('g3', 'Pedro', baja: true),
              pestana: PestanaFicha.expediente,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(avisoExpedienteVacio), findsOneWidget);
      expect(find.textContaining('Baja el 02/12/2026'), findsOneWidget);
      await tester.tap(find.text('Resumen'));
      await tester.pumpAndSettle();
      expect(find.text('Días a pagar'), findsOneWidget);
    });
  });
}
