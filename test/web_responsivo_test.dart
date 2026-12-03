import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sgs_controlador_360/core/exportar.dart';
import 'package:sgs_controlador_360/core/plataforma.dart';
import 'package:sgs_controlador_360/core/responsivo.dart';
import 'package:sgs_controlador_360/core/tabla.dart';
import 'package:sgs_controlador_360/core/tema.dart';
import 'package:sgs_controlador_360/features/auth/auth_service.dart';
import 'package:sgs_controlador_360/features/bajas/bajas_service.dart';
import 'package:sgs_controlador_360/features/expedientes/expedientes_modelos.dart';
import 'package:sgs_controlador_360/features/panel/panel_escritorio.dart';
import 'package:sgs_controlador_360/features/panel/solo_celular_page.dart';
import 'package:sgs_controlador_360/features/supervisor/foto_en_vivo.dart';

Perfil perfil(String rol) =>
    Perfil(nombreCompleto: 'Ana López', rol: rol, regionId: null, activo: true);

Future<void> conTamano(WidgetTester tester, Size tamano) async {
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

class _Fila {
  final String nombre;
  final String region;
  final int dias;

  const _Fila(this.nombre, this.region, this.dias);
}

final _columnas = [
  ColumnaTabla<_Fila>(titulo: 'Nombre', texto: (f) => f.nombre),
  ColumnaTabla<_Fila>(
    titulo: 'Región',
    texto: (f) => f.region,
    filtrable: true,
  ),
  ColumnaTabla<_Fila>(
    titulo: 'Días',
    texto: (f) => '${f.dias}',
    valor: (f) => f.dias,
    numerica: true,
  ),
];

const _filas = [
  _Fila('Pedro Núñez', 'Norte', 3),
  _Fila('Ana Ruiz', 'Centro', 12),
  _Fila('Luis Paz', 'Norte', 1),
];

void main() {
  group('Tamaños de pantalla', () {
    test('móvil < 700, tableta 700–1100, escritorio > 1100', () {
      expect(tamanoPara(360), TamanoPantalla.movil);
      expect(tamanoPara(699), TamanoPantalla.movil);
      expect(tamanoPara(700), TamanoPantalla.tableta);
      expect(tamanoPara(1100), TamanoPantalla.tableta);
      expect(tamanoPara(1101), TamanoPantalla.escritorio);
      expect(tamanoPara(1920), TamanoPantalla.escritorio);
    });

    test('columnas de la cuadrícula: 1, 2, 3 y 4', () {
      expect(columnasPara(400), 1);
      expect(columnasPara(900), 2);
      expect(columnasPara(1200), 3);
      expect(columnasPara(1400), 4);
    });

    test('límites de ancho', () {
      expect(anchoMaximoPagina, double.infinity);
      expect(anchoMaximoFormulario, 720);
    });

    testWidgets('la página usa todo el ancho (Paso 17b)', (tester) async {
      await conTamano(tester, const Size(2400, 1000));
      late double ancho;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MarcoPagina(child: child!),
          home: Builder(
            builder: (context) {
              ancho = context.anchoPagina;
              return const Scaffold(body: SizedBox.expand());
            },
          ),
        ),
      );
      expect(ancho, 2400);
      expect(tester.getSize(find.byType(Scaffold)).width, 2400);
    });

    testWidgets('cuadrícula de 4 columnas en escritorio', (tester) async {
      await conTamano(tester, const Size(1400, 900));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CuadriculaTarjetas(
              espacio: 0,
              children: [
                for (var i = 0; i < 4; i++)
                  SizedBox(height: 50, key: ValueKey(i)),
              ],
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byKey(const ValueKey(0))).width, 350);
      expect(
        tester.getTopLeft(find.byKey(const ValueKey(3))).dy,
        tester.getTopLeft(find.byKey(const ValueKey(0))).dy,
      );
    });

    testWidgets('formulario: diálogo en escritorio, hoja en móvil', (
      tester,
    ) async {
      Future<void> abrir() async {
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => mostrarFormulario<void>(
                    context,
                    builder: (_) => const Text('Formulario'),
                  ),
                  child: const Text('Abrir'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();
      }

      await conTamano(tester, const Size(1300, 900));
      await abrir();
      expect(find.byType(Dialog), findsOneWidget);
      expect(
        tester
            .getSize(
              find
                  .descendant(
                    of: find.byType(Dialog),
                    matching: find.byType(Material),
                  )
                  .first,
            )
            .width,
        lessThanOrEqualTo(anchoMaximoFormulario),
      );

      // Se cierra todo antes de probar el tamaño de celular.
      await tester.pumpWidget(const SizedBox());
      await conTamano(tester, const Size(400, 800));
      await abrir();
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(BottomSheet), findsOneWidget);
    });
  });

  group('Acceso por rol en la web', () {
    test('oficina permitida; supervisor y jefe regional bloqueados', () {
      for (final rol in [
        'rrhh',
        'administracion',
        'gerencia',
        'monitoreo',
        'jefe_operaciones',
      ]) {
        expect(rolBloqueadoEnWeb(rol, web: true), isFalse, reason: rol);
      }
      expect(rolBloqueadoEnWeb('supervisor', web: true), isTrue);
      expect(rolBloqueadoEnWeb('jefe_regional', web: true), isTrue);
      expect(rolBloqueadoEnWeb('desconocido', web: true), isTrue);
    });

    test('en el celular nadie se bloquea', () {
      expect(rolBloqueadoEnWeb('supervisor', web: false), isFalse);
      expect(rolBloqueadoEnWeb('jefe_regional', web: false), isFalse);
    });

    testWidgets('pantalla amable con botón de cerrar sesión', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: temaClaro(),
          home: SoloCelularPage(perfil: perfil('supervisor')),
        ),
      );
      expect(
        find.text('Este rol trabaja desde la app del celular'),
        findsOneWidget,
      );
      expect(find.text('Cerrar sesión'), findsOneWidget);
    });

    test('foto: en web se elige un archivo, en el celular se toma', () {
      expect(textoBotonFoto(web: true), 'Elegir foto (JPG)');
      expect(textoBotonFoto(web: false), 'Tomar foto');
      expect(textoBotonFoto(repetir: true, web: false), 'Repetir foto');
    });
  });

  group('Exportaciones', () {
    test('en web se descargan; en el celular se comparten', () {
      expect(rutaExportacion(web: true), RutaExportacion.descarga);
      expect(rutaExportacion(web: false), RutaExportacion.compartir);
      expect(
        textoExportado('planilla.xlsx', web: true),
        'Descargando planilla.xlsx…',
      );
    });

    test('tipos de archivo', () {
      expect(mimePdf, 'application/pdf');
      expect(mimePng, 'image/png');
      expect(mimeExcel, contains('spreadsheetml'));
    });

    test('Excel de bajas y de documentos pendientes', () {
      final b = Baja.desdeFila({
        'baja_id': 'b1',
        'guardia_id': 'g1',
        'codigo_carnet': 'C1',
        'nombre_completo': 'Pedro',
        'puesto_nombre': 'Banco',
        'region_nombre': 'Norte',
        'fecha': '2026-12-01',
        'tipo': 'automatica_faltas',
        'dias_faltados': ['2026-11-28', '2026-11-29', '2026-11-30'],
      });
      final f = filasExcelBajas([b]);
      expect(f.single.length, encabezadosExcelBajas.length);
      expect(f.single[4], '01/12/2026');
      expect(f.single[5], 'Automática por faltas');
      expect(f.single[8], 'No');

      final a = filasExcelAlertas(const [
        AlertaDocumento(
          guardiaId: 'g1',
          guardiaNombre: 'Pedro',
          tipoNombre: 'Penales',
          problema: 'vencido',
          dias: -3,
        ),
      ]);
      expect(a.single.length, encabezadosExcelAlertas.length);
      expect(a.single[5], 'Vencido');
      expect(a.single[7], 'Penales vencido hace 3 días');
    });
  });

  group('Tabla de escritorio', () {
    test('ordenar por texto y por número', () {
      final porNombre = procesarFilas(
        _filas,
        columnas: _columnas,
        ordenColumna: 0,
      );
      expect(porNombre.map((f) => f.nombre).first, 'Ana Ruiz');
      final porDias = procesarFilas(
        _filas,
        columnas: _columnas,
        ordenColumna: 2,
        ascendente: false,
      );
      expect(porDias.map((f) => f.dias).toList(), [12, 3, 1]);
    });

    test('buscar sin tildes y filtrar por columna', () {
      expect(
        procesarFilas(_filas, columnas: _columnas, buscar: 'nunez').length,
        1,
      );
      expect(
        procesarFilas(
          _filas,
          columnas: _columnas,
          filtros: {1: 'Norte'},
        ).length,
        2,
      );
    });

    testWidgets('encabezado, orden al hacer clic y búsqueda', (tester) async {
      await conTamano(tester, const Size(1200, 800));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TablaDatos<_Fila>(filas: _filas, columnas: _columnas),
          ),
        ),
      );
      expect(find.text('Nombre'), findsOneWidget);
      expect(find.text('3 filas'), findsOneWidget);
      await tester.tap(find.text('Días'));
      await tester.pump();
      expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
      final yUno = tester.getTopLeft(find.text('Luis Paz')).dy;
      final yDoce = tester.getTopLeft(find.text('Ana Ruiz')).dy;
      expect(yUno, lessThan(yDoce));
      await tester.enterText(find.byType(TextField).first, 'ana');
      await tester.pump();
      expect(find.text('1 de 3 filas'), findsOneWidget);
    });
  });

  group('Panel de escritorio', () {
    testWidgets('menú lateral con usuario, salir y secciones', (tester) async {
      await conTamano(tester, const Size(1300, 900));
      await tester.pumpWidget(
        MaterialApp(
          theme: temaClaro(),
          home: PanelEscritorio(
            perfil: perfil('rrhh'),
            seccion: 'RRHH',
            secciones: [
              SeccionPanel(
                titulo: 'Tardanzas',
                icono: Icons.timer,
                constructor: (_) => const Text('contenido tardanzas'),
              ),
              SeccionPanel(
                titulo: 'Planilla',
                icono: Icons.request_quote,
                constructor: (_) => const Text('contenido planilla'),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ana López'), findsOneWidget);
      expect(find.byTooltip('Cerrar sesión'), findsOneWidget);
      expect(find.text('contenido tardanzas'), findsOneWidget);
      await tester.tap(find.text('Planilla'));
      await tester.pumpAndSettle();
      expect(find.text('contenido planilla'), findsOneWidget);
    });
  });
}
