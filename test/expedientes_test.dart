import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sgs_controlador_360/core/tema.dart';
import 'package:sgs_controlador_360/features/expedientes/expedientes_modelos.dart';
import 'package:sgs_controlador_360/features/expedientes/expedientes_widgets.dart';

AlertaDocumento al(
  String guardia,
  String tipo,
  String problema, {
  String id = '',
  String region = 'Región Norte',
  String? regionId = 'r1',
  String puesto = 'Banco Central',
  int? dias,
  String? vence,
  String carnet = '',
}) => AlertaDocumento(
  guardiaId: id.isEmpty ? guardia : id,
  guardiaNombre: guardia,
  codigoCarnet: carnet,
  regionId: regionId,
  regionNombre: region,
  puestoNombre: puesto,
  tipoNombre: tipo,
  problema: problema,
  dias: dias,
  fechaVencimiento: vence,
);

DocumentoExpediente doc(
  String estado, {
  int? dias,
  String? vence,
  bool entregado = false,
}) => DocumentoExpediente(
  tipoId: 't',
  codigo: 'penales',
  nombre: 'Penales',
  estado: estado,
  dias: dias,
  fechaVencimiento: vence,
  entregado: entregado,
);

void main() {
  group('Modelos', () {
    test('Expediente.desdeJson lee guardia, datos y documentos', () {
      final e = Expediente.desdeJson({
        'guardia': {
          'id': 'g1',
          'nombre': 'Pedro López',
          'codigo_carnet': 'SGS-001',
          'activo': true,
        },
        'datos': {
          'genero': 'masculino',
          'fecha_nacimiento': '1990-05-01',
          'cuenta_bac': '123456789',
          'reemplazo_dni': '0801199012345',
        },
        'documentos': [
          {
            'tipo_id': 't1',
            'codigo': 'penales',
            'nombre': 'Penales',
            'obligatorio': true,
            'vigencia_meses': 6,
            'entregado': true,
            'fecha_emision': '2026-01-10',
            'fecha_vencimiento': '2026-07-10',
            'archivo_ruta': 'e/g1/penales-x.pdf',
            'estado': 'vencido',
            'dias': -12,
          },
          {
            'tipo_id': 't2',
            'codigo': 'perfil',
            'nombre': 'Perfil',
            'obligatorio': true,
            'vigencia_meses': null,
            'entregado': false,
            'estado': 'ok',
            'dias': null,
          },
        ],
      });
      expect(e.nombre, 'Pedro López');
      expect(e.datos!.genero, 'masculino');
      expect(e.datos!.cuentaBac, '123456789');
      expect(e.documentos.first.vigenciaMeses, 6);
      expect(e.documentos.first.dias, -12);
      expect(e.documentos.first.tieneArchivo, isTrue);
      expect(e.documentos.last.vigenciaMeses, isNull);
      expect(e.docsObligatorios, 2);
      expect(e.docsAlDia, 1);
    });

    test('Expediente sin datos', () {
      final e = Expediente.desdeJson({
        'guardia': {'id': 'g', 'nombre': 'Ana'},
        'datos': null,
        'documentos': [],
      });
      expect(e.datos, isNull);
      expect(e.documentos, isEmpty);
    });

    test('AlertaDocumento y ResumenExpediente desde fila', () {
      final a = AlertaDocumento.desdeFila({
        'guardia_id': 'g1',
        'guardia_nombre': 'Pedro',
        'codigo_carnet': 'C1',
        'region_id': null,
        'region_nombre': null,
        'puesto_nombre': null,
        'tipo_id': 't',
        'tipo_nombre': 'Penales',
        'problema': 'vencido',
        'fecha_vencimiento': '2026-11-21T00:00:00',
        'dias': '-12',
      });
      expect(a.regionNombre, 'Sin región');
      expect(a.puestoNombre, 'Sin puesto');
      expect(a.fechaVencimiento, '2026-11-21');
      expect(a.dias, -12);

      final r = ResumenExpediente.desdeFila({
        'guardia_id': 'g1',
        'nombre': 'Pedro',
        'docs_total': 5,
        'docs_ok': 3,
        'faltantes': 1,
        'vencidos': 1,
        'por_vencer': 0,
      });
      expect(r.tienePendientes, isTrue);
      expect(r.avance, closeTo(0.6, 0.001));
    });

    test('DatosExpediente.aParametros: vacíos a null y DNI sin guiones', () {
      final p = const DatosExpediente(
        genero: 'femenino',
        proyecto: '  ',
        reemplazoDni: '0801-1990-12345',
        cuentaBac: '123456',
      ).aParametros('g1');
      expect(p['p_guardia_id'], 'g1');
      expect(p['p_genero'], 'femenino');
      expect(p['p_proyecto'], isNull);
      expect(p['p_reemplazo_dni'], '0801199012345');
      expect(p['p_cuenta_bac'], '123456');
      expect(p.containsKey('p_motivo_renuncia'), isTrue);
    });

    test('TipoDocumento desde fila', () {
      final t = TipoDocumento.desdeFila({
        'id': 'x',
        'codigo': 'penales',
        'nombre': 'Penales',
        'vigencia_meses': 6,
        'obligatorio': false,
        'orden': 2,
        'activo': false,
      });
      expect(t.vigenciaMeses, 6);
      expect(t.obligatorio, isFalse);
      expect(t.activo, isFalse);
      expect(textoVigencia(t.vigenciaMeses), '6 meses');
      expect(textoVigencia(1), '1 mes');
      expect(textoVigencia(null), 'Sin vigencia');
    });
  });

  group('Textos de estados y alertas', () {
    test('nombre de cada estado', () {
      expect(nombreEstado('ok'), 'Al día');
      expect(nombreEstado('por_vencer'), 'Por vencer');
      expect(nombreEstado('vencido'), 'Vencido');
      expect(nombreEstado('faltante'), 'Faltante');
      expect(nombreEstado('pendiente'), 'Pendiente');
      expect(nombreEstado('opcional'), 'Opcional');
    });

    test('detalle del documento', () {
      expect(
        detalleEstado(doc('ok', vence: '2027-01-31')),
        'Vigente hasta 31/01/2027',
      );
      expect(detalleEstado(doc('ok')), 'Entregado');
      expect(detalleEstado(doc('vencido', dias: -12)), 'Vencido hace 12 días');
      expect(detalleEstado(doc('vencido', dias: -1)), 'Vencido hace 1 día');
      expect(detalleEstado(doc('por_vencer', dias: 5)), 'Vence en 5 días');
      expect(detalleEstado(doc('por_vencer', dias: 1)), 'Vence mañana');
      expect(detalleEstado(doc('por_vencer', dias: 0)), 'Vence hoy');
      expect(
        detalleEstado(doc('faltante', dias: 3)),
        'No entregado (3 días de retraso)',
      );
      expect(
        detalleEstado(doc('pendiente', dias: -2)),
        'Aún en plazo (quedan 2 días)',
      );
      expect(detalleEstado(doc('opcional')), 'No obligatorio');
    });

    test('chips de alertas', () {
      expect(
        textoAlerta(al('P', 'Penales', 'vencido', dias: -12)),
        'Penales vencido hace 12 días',
      );
      expect(
        textoAlerta(al('P', 'Perfil', 'faltante', dias: 3)),
        'Falta Perfil (3 días de retraso)',
      );
      expect(
        textoAlerta(al('P', 'Perfil', 'faltante', dias: 0)),
        'Falta Perfil',
      );
      expect(
        textoAlerta(al('P', 'Penales', 'por_vencer', dias: 5)),
        'Penales vence en 5 días',
      );
      expect(
        textoAlerta(al('P', 'Penales', 'por_vencer', dias: 0)),
        'Penales vence hoy',
      );
    });

    test('tono de cada estado', () {
      expect(tonoEstado('vencido'), TonoDocumento.rojo);
      expect(tonoEstado('faltante'), TonoDocumento.naranja);
      expect(tonoEstado('por_vencer'), TonoDocumento.amarillo);
      expect(tonoEstado('ok'), TonoDocumento.verde);
      expect(tonoEstado('pendiente'), TonoDocumento.azul);
      expect(tonoEstado('opcional'), TonoDocumento.gris);
    });

    test('colores: cada tono usa los colores del tema', () {
      final esquema = ColorScheme.fromSeed(seedColor: ColoresSgs.azul);
      const est = ColoresEstado.claro;
      expect(coloresTono(TonoDocumento.rojo, est, esquema).$2, est.alertaFondo);
      expect(
        coloresTono(TonoDocumento.naranja, est, esquema).$2,
        est.tardeFondo,
      );
      expect(coloresTono(TonoDocumento.verde, est, esquema).$2, est.okFondo);
      expect(coloresTono(TonoDocumento.amarillo, est, esquema), amarilloClaro);
      final oscuro = ColorScheme.fromSeed(
        seedColor: ColoresSgs.azul,
        brightness: Brightness.dark,
      );
      expect(
        coloresTono(TonoDocumento.amarillo, ColoresEstado.oscuro, oscuro),
        amarilloOscuro,
      );
    });

    test('cada estado tiene ícono propio (no solo color)', () {
      final iconos = estadosDocumento.map(iconoEstado).toSet();
      expect(iconos.length, estadosDocumento.length);
    });

    testWidgets('ChipEstado muestra ícono y texto', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: temaClaro(),
          home: const Scaffold(
            body: ChipEstado('vencido', texto: 'Penales vencido hace 12 días'),
          ),
        ),
      );
      expect(find.text('Penales vencido hace 12 días'), findsOneWidget);
      expect(find.byIcon(Icons.error), findsOneWidget);
    });

    testWidgets('FilaTotales muestra los 3 totales con texto', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: temaClaro(),
          home: const Scaffold(
            body: FilaTotales(
              totales: TotalesDocumentos(
                vencidos: 4,
                faltantes: 2,
                porVencer: 7,
              ),
            ),
          ),
        ),
      );
      expect(find.text('Vencidos'), findsOneWidget);
      expect(find.text('Faltantes'), findsOneWidget);
      expect(find.text('Por vencer'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
    });
  });

  group('Agrupación', () {
    final alertas = [
      al('Pedro López', 'Perfil', 'faltante', dias: 2),
      al('Pedro López', 'Penales', 'vencido', dias: -3),
      al('Ana Ruiz', 'Antecedentes', 'por_vencer', dias: 10),
      al(
        'Luis Paz',
        'Penales',
        'vencido',
        region: 'Región Centro',
        regionId: 'r2',
        puesto: 'Mall',
      ),
      al(
        'Sin Región',
        'Perfil',
        'faltante',
        region: 'Sin región',
        regionId: null,
      ),
    ];

    test('totales por problema y guardias', () {
      final t = totalesDe(alertas);
      expect(t.vencidos, 2);
      expect(t.faltantes, 2);
      expect(t.porVencer, 1);
      expect(t.guardias, 4);
      expect(t.total, 5);
    });

    test('por región: alfabético y "Sin región" al final', () {
      final r = agruparPorRegion(alertas);
      expect(r.map((x) => x.regionNombre).toList(), [
        'Región Centro',
        'Región Norte',
        'Sin región',
      ]);
      final norte = r[1];
      expect(norte.guardias.length, 2);
      // Lo más grave primero: Pedro (vencido) antes que Ana (por vencer).
      expect(norte.guardias.first.nombre, 'Pedro López');
      // Dentro del guardia: vencido antes que faltante.
      expect(norte.guardias.first.alertas.first.problema, 'vencido');
      expect(norte.totales.vencidos, 1);
    });

    test('filtrar por texto, carnet, región y problema', () {
      final l = [
        ...alertas,
        al('José Núñez', 'Perfil', 'faltante', carnet: 'SGS-77'),
      ];
      expect(filtrarAlertas(l, buscar: 'pedro').length, 2);
      expect(filtrarAlertas(l, buscar: 'jose nunez').length, 1);
      expect(filtrarAlertas(l, buscar: 'sgs-77').length, 1);
      expect(filtrarAlertas(l, regionNombre: 'Región Centro').length, 1);
      expect(filtrarAlertas(l, problema: 'faltante').length, 3);
    });

    test('resúmenes agrupados por región', () {
      final g = agruparResumenesPorRegion(const [
        ResumenExpediente(guardiaId: '1', nombre: 'Zoe', regionNombre: 'Norte'),
        ResumenExpediente(guardiaId: '2', nombre: 'Ana', regionNombre: 'Norte'),
        ResumenExpediente(guardiaId: '3', nombre: 'Leo'),
        ResumenExpediente(
          guardiaId: '4',
          nombre: 'Bea',
          regionNombre: 'Centro',
        ),
      ]);
      expect(g.keys.toList(), ['Centro', 'Norte', 'Sin región']);
      expect(g['Norte']!.map((r) => r.nombre).toList(), ['Ana', 'Zoe']);
    });
  });

  group('Mensaje al jefe regional', () {
    final norte = agruparPorRegion([
      al('Pedro López', 'Penales', 'vencido', dias: -12),
      al('Pedro López', 'Perfil', 'faltante', dias: 3),
      al('Ana Ruiz', 'Perfil', 'faltante', puesto: 'Mall Multiplaza'),
    ]);

    test('una región: saludo al jefe y una línea por guardia', () {
      final m = mensajeAviso(norte);
      expect(
        m,
        startsWith(
          'Hola, jefe regional de Región Norte. Estos guardias tienen '
          'documentos pendientes:\n'
          '• Pedro López (Banco Central): Penales vencido; falta Perfil\n'
          '• Ana Ruiz (Mall Multiplaza): Falta Perfil',
        ),
      );
    });

    test('por vencer muestra la fecha', () {
      final m = mensajeAviso(
        agruparPorRegion([
          al('Ana', 'Penales', 'por_vencer', dias: 5, vence: '2026-12-08'),
        ]),
      );
      expect(m, contains('• Ana (Banco Central): Penales vence el 08/12/2026'));
    });

    test('varias regiones: separadas por región', () {
      final m = mensajeAviso(
        agruparPorRegion([
          al('Pedro', 'Penales', 'vencido'),
          al(
            'Luis',
            'Perfil',
            'faltante',
            region: 'Región Centro',
            regionId: 'r2',
          ),
        ]),
      );
      expect(m, startsWith('Hola, jefes regionales.'));
      expect(m.indexOf('Región Centro:'), lessThan(m.indexOf('Región Norte:')));
    });

    test('sin pendientes', () {
      expect(mensajeAviso(const []), contains('No hay guardias'));
    });

    test('enlace de WhatsApp codificado', () {
      final e = enlaceWhatsApp('Hola, jefe\n• Pedro: falta Perfil & más');
      expect(e, startsWith('https://wa.me/?text='));
      expect(e, isNot(contains(' ')));
      expect(e, isNot(contains('\n')));
      expect(e, contains('%0A'));
      expect(e, contains('%26'));
      final texto = Uri.decodeComponent(e.split('text=')[1]);
      expect(texto, 'Hola, jefe\n• Pedro: falta Perfil & más');
    });

    test('enlace de correo con asunto y cuerpo', () {
      final e = enlaceCorreo('Hola\nPedro');
      expect(
        e,
        startsWith(
          'mailto:?subject=Documentos%20pendientes%20de%20guardias&body=',
        ),
      );
      final u = Uri.parse(e);
      expect(u.queryParameters['subject'], asuntoCorreoDocumentos);
      expect(u.queryParameters['body'], 'Hola\nPedro');
    });
  });

  group('Validaciones', () {
    test('enmascarar cuentas y DNI', () {
      expect(enmascarar('1234567890'), '****7890');
      expect(enmascarar('0801-1990-12345'), '****2345');
      expect(enmascarar('123'), '****');
      expect(enmascarar(''), '');
      expect(enmascarar(null), '');
    });

    test('cuentas: solo dígitos y opcionales', () {
      expect(validarCuenta(''), isNull);
      expect(validarCuenta('123456789'), isNull);
      expect(validarCuenta('12-345'), isNotNull);
      expect(validarCuenta('abc123456'), isNotNull);
      expect(validarCuenta('123'), isNotNull);
    });

    test('DNI del reemplazo de 13 dígitos', () {
      expect(validarDniReemplazo(''), isNull);
      expect(validarDniReemplazo('0801199012345'), isNull);
      expect(validarDniReemplazo('0801-1990-12345'), isNull);
      expect(
        validarDniReemplazo('080119901234'),
        'El DNI debe tener 13 dígitos.',
      );
      expect(validarDniReemplazo('08011990123a5'), isNotNull);
    });

    test('reemplazo: nombre y DNI van juntos', () {
      expect(validarReemplazo('', ''), isEmpty);
      expect(validarReemplazo('Juan Pérez', '0801199012345'), isEmpty);
      expect(validarReemplazo('Juan Pérez', '').containsKey('dni'), isTrue);
      expect(
        validarReemplazo('', '0801199012345').containsKey('nombre'),
        isTrue,
      );
      expect(validarReemplazo('Juan', '123').containsKey('dni'), isTrue);
    });

    test('fechas generales', () {
      const hoy = '2026-12-03';
      expect(validarFechasGenerales(hoy: hoy), isNull);
      expect(
        validarFechasGenerales(
          nacimiento: '1990-01-01',
          ingreso: '2020-01-01',
          hoy: hoy,
        ),
        isNull,
      );
      expect(
        validarFechasGenerales(nacimiento: '2027-01-01', hoy: hoy),
        isNotNull,
      );
      expect(
        validarFechasGenerales(
          nacimiento: '2000-01-01',
          ingreso: '1999-01-01',
          hoy: hoy,
        ),
        isNotNull,
      );
    });

    test('fecha de emisión obligatoria si el tipo vence', () {
      const hoy = '2026-12-03';
      expect(validarFechaEmision(null, vigenciaMeses: 6, hoy: hoy), isNotNull);
      expect(validarFechaEmision(null, vigenciaMeses: null, hoy: hoy), isNull);
      expect(
        validarFechaEmision('2026-12-01', vigenciaMeses: 6, hoy: hoy),
        isNull,
      );
      expect(
        validarFechaEmision('2026-12-04', vigenciaMeses: null, hoy: hoy),
        'La fecha de emisión no puede ser futura.',
      );
    });

    test('vencimiento calculado (recorta al fin de mes)', () {
      expect(vencimientoCalculado('2026-01-15', 6), '2026-07-15');
      expect(vencimientoCalculado('2026-08-31', 6), '2027-02-28');
      expect(vencimientoCalculado('2026-11-30', 3), '2027-02-28');
      expect(vencimientoCalculado('2026-01-31', 12), '2027-01-31');
      expect(vencimientoCalculado(null, 6), isNull);
      expect(vencimientoCalculado('2026-01-15', null), isNull);
    });

    test('archivo: tipo y tamaño', () {
      expect(validarArchivo('penales.pdf', 1000), isNull);
      expect(validarArchivo('FOTO.JPEG', 1000), isNull);
      expect(validarArchivo('foto.png', maxBytesArchivo), isNull);
      expect(
        validarArchivo('foto.png', maxBytesArchivo + 1),
        'El archivo pesa más de 5 MB. Elige uno más liviano.',
      );
      expect(
        validarArchivo('doc.docx', 1000),
        'Solo se aceptan archivos PDF, JPG o PNG.',
      );
      expect(validarArchivo('sinextension', 1000), isNotNull);
      expect(validarArchivo('a.pdf', 0), isNotNull);
      expect(extensionArchivo('x.JPEG'), 'jpg');
      expect(tipoContenido('pdf'), 'application/pdf');
      expect(tipoContenido('png'), 'image/png');
      expect(tipoContenido('jpg'), 'image/jpeg');
    });

    test('ruta del archivo', () {
      expect(
        rutaDocumento(
          empresaId: 'e1',
          guardiaId: 'g1',
          codigoTipo: 'penales',
          uuid: 'u1',
          ext: 'pdf',
        ),
        'e1/g1/penales-u1.pdf',
      );
    });

    test('roles', () {
      expect(puedeEditarExpedientes('rrhh'), isTrue);
      expect(puedeEditarExpedientes('administracion'), isFalse);
      expect(puedeVerExpedientes('administracion'), isTrue);
      expect(puedeVerExpedientes('jefe_regional'), isFalse);
      expect(contar(1, 'guardia', 'guardias'), '1 guardia');
      expect(contar(3, 'guardia', 'guardias'), '3 guardias');
    });
  });
}
