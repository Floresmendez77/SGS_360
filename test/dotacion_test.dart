import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sgs_controlador_360/features/dotacion/dotacion_service.dart';
import 'package:sgs_controlador_360/features/monitoreo/alertas_tab.dart';
import 'package:sgs_controlador_360/features/monitoreo/monitoreo_service.dart';
import 'package:sgs_controlador_360/features/rrhh/rrhh_service.dart';

DotacionPuesto puesto(
  String nombre, {
  int dotacion = 2,
  int presentes = 2,
  bool falta = false,
}) => DotacionPuesto(
  puestoId: nombre,
  puestoNombre: nombre,
  regionId: null,
  dotacionRequerida: dotacion,
  programados: dotacion,
  presentes: presentes,
  tardaron: 0,
  ausentes: 0,
  sinVerificar: 0,
  faltaDotacion: falta,
);

Faltista faltista(
  String nombre,
  String situacion, {
  String puesto = 'Banco',
  String entrada = '07:00:00',
}) => Faltista(
  guardiaId: nombre,
  codigoCarnet: 'C-$nombre',
  nombreCompleto: nombre,
  puestoId: puesto,
  puestoNombre: puesto,
  regionId: null,
  horaEntrada: entrada,
  horaSalida: '19:00:00',
  situacion: situacion,
  motivo: null,
  asistenciaId: null,
);

void main() {
  group('textos "X de Y"', () {
    test('textoXdeY y presentes / dotación', () {
      expect(textoXdeY(3, 5), '3 de 5');
      expect(textoXdeY(0, 0), '0 de 0');
      expect(textoPresentesDotacion(3, 5), '3 / 5');
    });

    test('mismo mensaje que la alerta del servidor', () {
      expect(
        mensajeDotacionIncompleta(2, 4),
        'Dotación incompleta: hay 2 de 4 guardias requeridos',
      );
    });

    test('turno recorta los segundos', () {
      expect(textoTurno('07:00:00', '19:00:00'), '07:00 a 19:00');
      expect(faltista('A', 'no_asistio').turno, '07:00 a 19:00');
    });
  });

  group('lectura de filas del RPC', () {
    test('dotacion_del_dia con números como texto o nulos', () {
      final p = DotacionPuesto.desdeFila({
        'puesto_id': 'p1',
        'puesto_nombre': 'Banco',
        'region_id': null,
        'dotacion_requerida': 4,
        'programados': '4',
        'presentes': 1,
        'tardaron': null,
        'ausentes': 2,
        'sin_verificar': 1,
        'falta_dotacion': true,
      });
      expect(p.dotacionRequerida, 4);
      expect(p.programados, 4);
      expect(p.tardaron, 0);
      expect(p.faltan, 3);
      expect(p.faltaDotacion, isTrue);
    });

    test('faltistas_del_dia: motivo vacío queda nulo', () {
      final f = Faltista.desdeFila({
        'guardia_id': 'g1',
        'codigo_carnet': 'G001',
        'nombre_completo': 'Ana',
        'puesto_id': 'p1',
        'puesto_nombre': 'Banco',
        'region_id': 'r1',
        'hora_entrada': '06:00:00',
        'hora_salida': '18:00:00',
        'situacion': 'sin_verificar',
        'motivo': '  ',
        'asistencia_id': null,
      });
      expect(f.sinVerificar, isTrue);
      expect(f.motivo, isNull);
      expect(f.asistenciaId, isNull);
    });
  });

  group('orden de dotación', () {
    test('falta dotación arriba, más faltantes primero, luego nombre', () {
      final r = ordenarDotacion([
        puesto('zeta'),
        puesto('Bodega', dotacion: 3, presentes: 2, falta: true),
        puesto('alfa'),
        puesto('Casa', dotacion: 5, presentes: 1, falta: true),
        puesto('Aduana', dotacion: 3, presentes: 2, falta: true),
      ]);
      expect(r.map((p) => p.puestoNombre), [
        'Casa', // faltan 4
        'Aduana', // faltan 1, por nombre
        'Bodega',
        'alfa', // completos por nombre sin importar mayúsculas
        'zeta',
      ]);
    });

    test('no cambia la lista original', () {
      final original = [puesto('b'), puesto('a')];
      ordenarDotacion(original);
      expect(original.first.puestoNombre, 'b');
    });

    test('faltan nunca es negativo', () {
      expect(puesto('x', dotacion: 2, presentes: 5).faltan, 0);
    });
  });

  group('agrupado de faltistas', () {
    test('separa por situación e ignora desconocidas', () {
      final g = agruparFaltistas([
        faltista('Ana', 'no_asistio'),
        faltista('Beto', 'sin_verificar'),
        faltista('Caro', 'otra_cosa'),
        faltista('Dani', 'no_asistio'),
      ]);
      expect(g.noAsistio.map((f) => f.nombreCompleto), ['Ana', 'Dani']);
      expect(g.sinVerificar.map((f) => f.nombreCompleto), ['Beto']);
    });

    test('ordena por puesto, hora de entrada y nombre', () {
      final g = agruparFaltistas([
        faltista('Zoe', 'sin_verificar', puesto: 'Banco', entrada: '07:00'),
        faltista('Luis', 'sin_verificar', puesto: 'aduana', entrada: '19:00'),
        faltista('Ana', 'sin_verificar', puesto: 'Banco', entrada: '07:00'),
        faltista('Mia', 'sin_verificar', puesto: 'Banco', entrada: '06:00'),
        faltista('Eva', 'sin_verificar', puesto: 'aduana', entrada: '07:00'),
      ]);
      expect(g.sinVerificar.map((f) => f.nombreCompleto), [
        'Eva',
        'Luis',
        'Mia',
        'Ana',
        'Zoe',
      ]);
    });

    test('lista vacía da dos grupos vacíos', () {
      final g = agruparFaltistas([]);
      expect(g.noAsistio, isEmpty);
      expect(g.sinVerificar, isEmpty);
    });
  });

  group('resumen de Gerencia', () {
    test('cuenta completas e incompletas', () {
      final r = resumenDotacion([
        puesto('a'),
        puesto('b', falta: true),
        puesto('c'),
      ]);
      expect(r.completas, 2);
      expect(r.incompletas, 1);
      expect(resumenDotacion([]), (completas: 0, incompletas: 0));
    });
  });

  group('validaciones', () {
    test('dotación de 0 a 500', () {
      expect(validarDotacion('0'), isNull);
      expect(validarDotacion(' 500 '), isNull);
      expect(validarDotacion(''), isNotNull);
      expect(validarDotacion('501'), isNotNull);
      expect(validarDotacion('-1'), isNotNull);
      expect(validarDotacion('2.5'), isNotNull);
    });

    test('fecha: hoy hasta 45 días atrás', () {
      const hoy = '2026-12-02';
      expect(validarFechaDotacion(hoy, hoy), isNull);
      expect(validarFechaDotacion('2026-10-18', hoy), isNull); // 45 días
      expect(validarFechaDotacion('2026-10-17', hoy), isNotNull); // 46
      expect(validarFechaDotacion('2026-12-03', hoy), isNotNull); // futura
    });

    test('solo monitoreo y jefe_operaciones ven "Fijar dotación"', () {
      expect(puedeFijarDotacion('monitoreo'), isTrue);
      expect(puedeFijarDotacion('jefe_operaciones'), isTrue);
      expect(puedeFijarDotacion('rrhh'), isFalse);
      expect(puedeFijarDotacion('gerencia'), isFalse);
      expect(puedeFijarDotacion('supervisor'), isFalse);
    });
  });

  group('alerta dotacion_baja', () {
    test('tiene nombre e ícono propios', () {
      expect(tiposAlerta, contains('dotacion_baja'));
      expect(nombreTipoAlerta('dotacion_baja'), 'Dotación baja');
      final icono = iconoTipoAlerta('dotacion_baja');
      expect(icono, isNot(Icons.notifications_outlined));
      for (final t in tiposAlerta.where((t) => t != 'dotacion_baja')) {
        expect(iconoTipoAlerta(t), isNot(icono), reason: t);
      }
    });
  });

  group('falta manual precargada', () {
    AsignacionVigente a(String id, String guardia, String puesto) =>
        AsignacionVigente(
          id: id,
          guardiaId: guardia,
          puestoId: puesto,
          guardia: guardia,
          puesto: puesto,
          turno: '07:00 a 19:00',
        );

    test('elige la asignación del guardia, con su puesto si se sabe', () {
      final lista = [
        a('1', 'g1', 'p1'),
        a('2', 'g2', 'p1'),
        a('3', 'g2', 'p2'),
      ];
      expect(asignacionDelGuardia(lista, 'g2')?.id, '2');
      expect(asignacionDelGuardia(lista, 'g2', puestoId: 'p2')?.id, '3');
      expect(asignacionDelGuardia(lista, 'g2', puestoId: 'p9')?.id, '2');
      expect(asignacionDelGuardia(lista, 'g9'), isNull);
    });
  });
}
