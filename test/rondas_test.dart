import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sgs_controlador_360/core/tema.dart';
import 'package:sgs_controlador_360/features/monitoreo/alertas_tab.dart';
import 'package:sgs_controlador_360/features/monitoreo/monitoreo_service.dart';
import 'package:sgs_controlador_360/features/rondas/rondas_service.dart';
import 'package:sgs_controlador_360/features/rondas/rondas_widgets.dart';

ParadaRonda r(String situacion) => ParadaRonda.desdeFila({
  'fecha': '2026-12-02',
  'jefe_id': 'j1',
  'jefe_nombre': 'Juan',
  'puesto_id': 'p1',
  'puesto_nombre': 'Bodega',
  'orden': 1,
  'situacion': situacion,
  'puntos_total': 8,
  'puntos_escaneados': 3,
  'minutos_requeridos': 30,
});

void main() {
  group('Texto "X de Y puntos"', () {
    test('plural y singular', () {
      expect(textoPuntos(3, 8), '3 de 8 puntos');
      expect(textoPuntos(0, 0), '0 de 0 puntos');
      expect(textoPuntos(1, 1), '1 de 1 punto');
      expect(textoPuntos(0, 1), '0 de 1 punto');
    });

    test('la parada usa los datos del servidor', () {
      expect(r('en_curso').textoPuntosRonda, '3 de 8 puntos');
    });
  });

  group('Contador "18:20 de 30:00"', () {
    test('formato mm:ss', () {
      expect(formatoReloj(0), '00:00');
      expect(formatoReloj(5), '00:05');
      expect(formatoReloj(18 * 60 + 20), '18:20');
      expect(formatoReloj(125 * 60 + 3), '125:03');
      expect(formatoReloj(-4), '00:00');
    });

    test('texto completo con el mínimo', () {
      expect(textoContador(18 * 60 + 20, 30), '18:20 de 30:00 mínimo');
      expect(textoContador(0, 5), '00:00 de 05:00 mínimo');
      expect(textoContador(61, 240), '01:01 de 240:00 mínimo');
    });

    test('rebasar con el servidor no salta hacia atrás', () {
      // Mostrado 18:50 y el servidor dice 18 min: se mantiene.
      expect(rebasarSegundos(18 * 60 + 50, 18 * 60), 18 * 60 + 50);
      // El servidor va adelante: se toma su valor.
      expect(rebasarSegundos(17 * 60, 19 * 60), 19 * 60);
      // Lo mostrado se adelantó más de un minuto: se corrige.
      expect(rebasarSegundos(21 * 60, 19 * 60), 19 * 60);
      // Primera lectura.
      expect(rebasarSegundos(-1, 300), 300);
    });

    test('segundos del servidor desde minutos (enteros o decimales)', () {
      final p = ParadaRonda.desdeFila({'minutos': 12.5, 'situacion': 'x'});
      expect(p.segundosServidor, 750);
      expect(ParadaRonda.desdeFila({'situacion': 'x'}).segundosServidor, 0);
    });
  });

  group('"Faltan X min" y advertencia de ronda incompleta', () {
    test('faltan minutos redondeando hacia arriba', () {
      expect(
        textoFaltanMinutos(18 * 60 + 20, 30),
        'Faltan 12 min para el mínimo',
      );
      expect(
        textoFaltanMinutos(29 * 60 + 59, 30),
        'Faltan 1 min para el mínimo',
      );
      expect(textoFaltanMinutos(0, 30), 'Faltan 30 min para el mínimo');
      expect(textoFaltanMinutos(30 * 60, 30), isNull);
      expect(textoFaltanMinutos(31 * 60, 30), isNull);
    });

    test('advierte si faltan puntos o minutos', () {
      bool adv(int e, int t, int s, int m) => advertirIncompleta(
        escaneados: e,
        total: t,
        segundos: s,
        minutosMinimo: m,
      );
      expect(adv(8, 8, 30 * 60, 30), isFalse);
      expect(adv(8, 8, 45 * 60, 30), isFalse);
      expect(adv(7, 8, 45 * 60, 30), isTrue); // falta un punto
      expect(adv(8, 8, 30 * 60 - 1, 30), isTrue); // falta tiempo
      expect(adv(3, 8, 60, 30), isTrue);
    });

    test('motivos del aviso', () {
      expect(
        motivosIncompleta(
          escaneados: 6,
          total: 8,
          segundos: 20 * 60,
          minutosMinimo: 30,
        ),
        [
          'Faltan 2 puntos por escanear.',
          'Faltan 10 min para el mínimo de 30 min.',
        ],
      );
      expect(
        motivosIncompleta(
          escaneados: 7,
          total: 8,
          segundos: 40 * 60,
          minutosMinimo: 30,
        ),
        ['Falta 1 punto por escanear.'],
      );
    });
  });

  group('Chip de situación', () {
    test('texto y tono', () {
      expect(chipRonda('pendiente'), (
        texto: 'Pendiente',
        tono: TonoRonda.gris,
      ));
      expect(chipRonda('en_curso'), (texto: 'En curso', tono: TonoRonda.azul));
      expect(chipRonda('completa'), (texto: 'Completa', tono: TonoRonda.verde));
      expect(chipRonda('incompleta'), (
        texto: 'Incompleta',
        tono: TonoRonda.naranja,
      ));
      expect(chipRonda('sin_ronda'), (
        texto: 'Sin ronda',
        tono: TonoRonda.rojo,
      ));
      expect(chipRonda('otra'), (texto: 'otra', tono: TonoRonda.gris));
    });

    test('colores del tema', () {
      const est = ColoresEstado.claro;
      final esquema = temaClaro().colorScheme;
      expect(coloresChipRonda(TonoRonda.gris, est, esquema), (
        est.neutroFondo,
        est.neutroTexto,
      ));
      expect(coloresChipRonda(TonoRonda.azul, est, esquema), (
        esquema.primaryContainer,
        esquema.onPrimaryContainer,
      ));
      expect(coloresChipRonda(TonoRonda.verde, est, esquema), (
        est.okFondo,
        est.okTexto,
      ));
      expect(coloresChipRonda(TonoRonda.naranja, est, esquema), (
        est.tardeFondo,
        est.tardeTexto,
      ));
      expect(coloresChipRonda(TonoRonda.rojo, est, esquema), (
        est.alertaFondo,
        est.alertaTexto,
      ));
    });

    testWidgets('el chip pinta el color de su situación', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: temaClaro(),
          home: const Scaffold(body: ChipRonda(situacion: 'sin_ronda')),
        ),
      );
      final chip = tester.widget<Chip>(find.byType(Chip));
      expect(chip.backgroundColor, ColoresEstado.claro.alertaFondo);
      expect(find.text('Sin ronda'), findsOneWidget);
    });
  });

  group('Contenido del QR de un punto', () {
    test('usa codigo_qr tal cual', () {
      final p = PuntoControl.desdeFila({
        'id': 'a',
        'puesto_id': 'p1',
        'nombre': 'Portón norte',
        'codigo_qr': 'SGS-PC:7f3a 9B',
        'orden': 2,
        'activo': true,
      });
      expect(p.contenidoQr, 'SGS-PC:7f3a 9B');
      expect(contenidoQrPunto('  abc  '), '  abc  ');
    });

    test('sin código no hay QR', () {
      expect(contenidoQrPunto(null), isNull);
      expect(contenidoQrPunto(''), isNull);
      expect(contenidoQrPunto('   '), isNull);
      expect(PuntoControl.desdeFila({'codigo_qr': null}).contenidoQr, isNull);
    });
  });

  group('Otros', () {
    test('minutos de ronda de 5 a 240', () {
      expect(validarRondaMinutos('5'), isNull);
      expect(validarRondaMinutos('240'), isNull);
      expect(validarRondaMinutos('4'), isNotNull);
      expect(validarRondaMinutos('241'), isNotNull);
      expect(validarRondaMinutos('x'), isNotNull);
    });

    test('respuesta de escanear_punto', () {
      final e = EscaneoPunto.desdeJson({
        'punto': 'Portón',
        'escaneados': 3,
        'total': 8,
        'faltan': 5,
      });
      expect(e.mensaje, 'Portón registrado. Faltan 5.');
      expect(
        EscaneoPunto.desdeJson({'punto': 'Bodega', 'faltan': 1}).mensaje,
        'Bodega registrado. Falta 1.',
      );
      expect(
        EscaneoPunto.desdeJson({'punto': 'Fin', 'faltan': 0}).mensaje,
        'Fin registrado. Ya escaneaste todos.',
      );
    });

    test('conteo del día', () {
      final c = contarRondas([
        r('completa'),
        r('completa'),
        r('incompleta'),
        r('sin_ronda'),
        r('pendiente'),
        r('en_curso'),
      ]);
      expect(c.completas, 2);
      expect(c.incompletas, 1);
      expect(c.sinRonda, 1);
      expect(c.pendientes, 1);
      expect(c.enCurso, 1);
    });

    test('alerta ronda_incompleta con nombre, ícono propio y filtro', () {
      expect(tiposAlerta, contains('ronda_incompleta'));
      expect(nombreTipoAlerta('ronda_incompleta'), 'Ronda incompleta');
      final icono = iconoTipoAlerta('ronda_incompleta');
      expect(icono, isNot(Icons.notifications_outlined));
      for (final t in tiposAlerta.where((t) => t != 'ronda_incompleta')) {
        expect(iconoTipoAlerta(t), isNot(icono), reason: t);
      }
    });
  });
}
