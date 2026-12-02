import 'package:flutter_test/flutter_test.dart';
import 'package:sgs_controlador_360/core/errores.dart';
import 'package:sgs_controlador_360/features/dotacion/dotacion_service.dart';
import 'package:sgs_controlador_360/features/llamados/llamados_service.dart';
import 'package:sgs_controlador_360/features/supervisor/lista_service.dart';

GuardiaEnLista guardia(EstadoAsistencia estado, {int? cupo}) => GuardiaEnLista(
  asignacionId: 'a',
  nombre: 'G',
  fotoRuta: '',
  horaEntrada: '07:00:00',
  horaSalida: '19:00:00',
  diasLibres: const [],
  estado: estado,
  minutosTarde: estado == EstadoAsistencia.tardo ? 12 : 0,
  sinCarnet: false,
  cupo: cupo,
);

CupoDelDia cupo(int n, String nombre) => CupoDelDia(
  puestoId: 'p',
  puestoNombre: 'Banco',
  cupo: n,
  guardiaId: nombre,
  codigoCarnet: '',
  nombreCompleto: nombre,
  estado: 'asistio',
  minutosTarde: 0,
  horaLlegada: '07:02',
);

void main() {
  group('cupo', () {
    test('formato en 3 dígitos', () {
      expect(textoCupo(1), 'Cupo 001');
      expect(textoCupo(12), 'Cupo 012');
      expect(textoCupo(123), 'Cupo 123');
      expect(textoCupo(1000), 'Cupo 1000');
      expect(numeroCupo(7), '007');
    });

    test('fila de cupos_del_dia y orden por cupo', () {
      final c = CupoDelDia.desdeFila({
        'puesto_id': 'p',
        'puesto_nombre': 'Banco',
        'cupo': 2,
        'guardia_id': 'g',
        'codigo_carnet': 'G002',
        'nombre_completo': 'Ana López',
        'estado': 'tardo',
        'minutos_tarde': 15,
        'hora_llegada': '07:15:00',
      });
      expect(c.texto, '002 · Ana López · Tardó (15 min) · 07:15');
      final r = ordenarCupos([cupo(3, 'C'), cupo(1, 'A'), cupo(2, 'B')]);
      expect(r.map((x) => x.cupo), [1, 2, 3]);
    });
  });

  group('resumen "Presentes X de Y"', () {
    test('con y sin dotación', () {
      expect(textoPresentes(2, 3), 'Presentes 2 de 3');
      expect(textoPresentes(0, 4), 'Presentes 0 de 4');
      expect(textoPresentes(2, 0), 'Presentes 2'); // dotación 0: sin "de Y"
    });

    test('cuenta presentes y tardes, no ausentes ni pendientes', () {
      final lista = [
        guardia(EstadoAsistencia.presente, cupo: 1),
        guardia(EstadoAsistencia.tardo, cupo: 2),
        guardia(EstadoAsistencia.ausente),
        guardia(EstadoAsistencia.pendiente),
      ];
      expect(contarPresentes(lista), 2);
    });

    test('puntualidad', () {
      expect(textoPuntualidad(EstadoAsistencia.presente, 0), 'A tiempo');
      expect(
        textoPuntualidad(EstadoAsistencia.tardo, 12),
        'Con 12 minutos tarde',
      );
    });
  });

  group('botones de la tardanza según minutos', () {
    test('menos de 30: solo llamado', () {
      for (final m in [1, 15, 29]) {
        final a = accionesTardanza(m);
        expect(a.soloLlamado, isTrue, reason: '$m min');
        expect(a.resolver, isFalse, reason: '$m min');
        expect(a.llamado, isTrue);
      }
    });

    test('30 o más: compensada/descontar y llamado opcional', () {
      for (final m in [30, 31, 120]) {
        final a = accionesTardanza(m);
        expect(a.soloLlamado, isFalse, reason: '$m min');
        expect(a.resolver, isTrue, reason: '$m min');
        expect(a.llamado, isTrue);
      }
    });
  });

  group('llamados', () {
    test('"Verbales: X de 3"', () {
      expect(textoVerbales(0), 'Verbales: 0 de 3');
      expect(textoVerbales(2), 'Verbales: 2 de 3');
      expect(textoVerbales(3), 'Verbales: 3 de 3');
    });

    test('resumen completo desde la fila del RPC', () {
      final r = ResumenLlamados.desdeFila({
        'verbales_vigentes': 2,
        'escritos': 0,
        'proximo_tipo': 'verbal',
      });
      expect(
        textoResumenLlamados(r),
        'Verbales: 2 de 3 · El próximo será: verbal',
      );
      final r2 = ResumenLlamados.desdeFila({
        'verbales_vigentes': '3',
        'escritos': 1,
        'proximo_tipo': 'escrito',
      });
      expect(
        textoResumenLlamados(r2),
        'Verbales: 3 de 3 · El próximo será: escrito',
      );
    });

    test('mensaje después de registrar', () {
      expect(
        mensajeLlamadoRegistrado('verbal'),
        'Se registró un llamado VERBAL',
      );
      expect(
        mensajeLlamadoRegistrado('escrito'),
        'Se registró un llamado ESCRITO. Debe entregarse por escrito al guardia',
      );
    });

    test('quién registra y quién ve', () {
      expect(puedeRegistrarLlamado('rrhh'), isTrue);
      expect(puedeRegistrarLlamado('jefe_operaciones'), isTrue);
      expect(puedeRegistrarLlamado('gerencia'), isFalse);
      expect(puedeVerLlamados('gerencia'), isTrue);
      expect(puedeVerLlamados('monitoreo'), isFalse);
      expect(puedeVerLlamados('supervisor'), isFalse);
    });

    test('historial: más reciente arriba', () {
      Llamado l(String id, String fecha) => Llamado(
        id: id,
        guardiaId: 'g',
        tipo: 'verbal',
        motivo: 'm',
        fecha: fecha,
        asistenciaId: null,
        creadoEn: null,
      );
      final r = ordenarLlamados([
        l('a', '2026-10-01'),
        l('b', '2026-12-01'),
        l('c', '2026-11-01'),
      ]);
      expect(r.map((x) => x.id), ['b', 'c', 'a']);
    });
  });

  group('errores del servidor', () {
    test('mensajes nuevos pasan tal cual', () {
      const m =
          'Una tardanza de menos de 30 minutos no descuenta el día; '
          'registra un llamado de atención';
      expect(traducirErrorBase('P0001', m), m);
    });

    test('errores técnicos se traducen', () {
      expect(
        traducirErrorBase('23514', 'violates check constraint "motivo_len"'),
        'El motivo debe tener al menos 5 letras.',
      );
      expect(
        traducirErrorBase('PGRST202', 'Could not find the function'),
        contains('todavía no tiene esta función'),
      );
      expect(
        traducirErrorBase('23503', 'violates foreign key constraint'),
        isNot(contains('foreign')),
      );
    });
  });
}
