import 'package:flutter_test/flutter_test.dart';
import 'package:sgs_controlador_360/core/errores.dart';
import 'package:sgs_controlador_360/features/guardias/editar_guardia_pages.dart';
import 'package:sgs_controlador_360/features/guardias/guardias_logica.dart';
import 'package:sgs_controlador_360/features/guardias/guardias_service.dart';
import 'package:sgs_controlador_360/features/guardias/guardias_tab.dart';

const empresa = '11111111-1111-1111-1111-111111111111';
const guardia = '22222222-2222-2222-2222-222222222222';

void main() {
  group('DNI', () {
    test('normaliza quitando guiones y espacios', () {
      expect(normalizarDni('0801-1990-12345'), '0801199012345');
      expect(normalizarDni(' 0801 1990 12345 '), '0801199012345');
      expect(normalizarDni('0801199012345'), '0801199012345');
      expect(normalizarDni('0801--1990-12345'), '0801199012345');
    });

    test('válido: 13 dígitos con o sin guiones', () {
      expect(validarDni('0801-1990-12345'), isNull);
      expect(validarDni('0801199012345'), isNull);
    });

    test('inválido', () {
      expect(validarDni(''), 'Escribe el DNI.');
      expect(validarDni('   '), 'Escribe el DNI.');
      expect(validarDni('0801-1990-1234'), 'El DNI debe tener 13 dígitos.');
      expect(validarDni('08011990123456'), 'El DNI debe tener 13 dígitos.');
      expect(
        validarDni('0801-1990-1234A'),
        'El DNI solo puede tener números y guiones.',
      );
      expect(
        validarDni('0801.1990.12345'),
        'El DNI solo puede tener números y guiones.',
      );
    });

    test('con guiones para mostrar', () {
      expect(dniConGuiones('0801199012345'), '0801-1990-12345');
      expect(dniConGuiones('123'), '123');
    });
  });

  group('nombre', () {
    test('limpia espacios', () {
      expect(limpiarNombre('  Juan   Pérez  López '), 'Juan Pérez López');
    });

    test('validación', () {
      expect(validarNombre('Juan Pérez'), isNull);
      expect(validarNombre('  María  José Núñez '), isNull);
      expect(validarNombre(''), 'Escribe el nombre completo.');
      expect(validarNombre('   '), 'Escribe el nombre completo.');
      expect(validarNombre('Juan'), 'Escribe nombre y apellido.');
      expect(validarNombre('Juan P3rez'), 'El nombre no puede tener números.');
      expect(validarNombre('A ${'b' * 120}'), contains('demasiado largo'));
    });
  });

  group('turno', () {
    test('hora para la base en formato HH:MM:SS', () {
      expect(horaBase(6, 0), '06:00:00');
      expect(horaBase(18, 5), '18:05:00');
      expect(horaBase(0, 0), '00:00:00');
    });

    test('horas obligatorias y distintas; cruzar medianoche es válido', () {
      expect(validarHoras('06:00:00', '18:00:00'), isNull);
      expect(validarHoras('18:00:00', '06:00:00'), isNull);
      expect(validarHoras(null, '06:00:00'), 'Elige la hora de entrada.');
      expect(validarHoras('06:00:00', null), 'Elige la hora de salida.');
      expect(validarHoras('06:00:00', '06:00:00'), contains('distintas'));
      expect(validarHoras('06:00', '06:00:00'), contains('distintas'));
    });

    test('días libres del 1 al 7, sin repetir, al menos un día de trabajo', () {
      expect(validarDiasLibres(const []), isNull);
      expect(validarDiasLibres(const [6, 7]), isNull);
      expect(validarDiasLibres(const [1, 2, 3, 4, 5, 6]), isNull);
      expect(validarDiasLibres(const [0]), 'Día libre no válido.');
      expect(validarDiasLibres(const [8]), 'Día libre no válido.');
      expect(validarDiasLibres(const [3, 3]), 'Hay días repetidos.');
      expect(
        validarDiasLibres(const [1, 2, 3, 4, 5, 6, 7]),
        'Debe trabajar al menos un día.',
      );
    });

    test('días para enviar ordenados y texto', () {
      expect(diasLibresParaEnviar({7, 1, 6}), [1, 6, 7]);
      expect(textoDiasLibres(const []), 'Ninguno');
      expect(textoDiasLibres(const [3]), 'miércoles');
      expect(textoDiasLibres(const [7, 6]), 'sábado y domingo');
      expect(textoDiasLibres(const [1, 3, 5]), 'lunes, miércoles y viernes');
    });

    test('fecha de inicio entre 7 días atrás y 60 adelante', () {
      const hoy = '2026-12-01';
      expect(validarFechaInicio(hoy, hoy), isNull);
      expect(validarFechaInicio('2026-11-24', hoy), isNull); // 7 atrás
      expect(validarFechaInicio('2027-01-30', hoy), isNull); // 60 adelante
      expect(validarFechaInicio('2026-11-23', hoy), contains('7 días'));
      expect(validarFechaInicio('2027-01-31', hoy), contains('60 días'));
    });

    test('partes de una hora de la base', () {
      final p = partesHora('18:30:00');
      expect(p.hora, 18);
      expect(p.minuto, 30);
    });
  });

  group('formulario Nuevo guardia', () {
    Map<String, String> validar({
      String nombre = 'Juan Pérez',
      String dni = '0801-1990-12345',
      String? puesto = 'p1',
      String? entrada = '06:00:00',
      String? salida = '18:00:00',
      List<int> dias = const [7],
      String fecha = '2026-12-01',
      bool foto = true,
    }) => validarNuevoGuardia(
      nombre: nombre,
      dni: dni,
      puestoId: puesto,
      entrada: entrada,
      salida: salida,
      diasLibres: dias,
      fechaInicio: fecha,
      hoy: '2026-12-01',
      tieneFoto: foto,
    );

    test('todo bien = sin errores', () {
      expect(validar(), isEmpty);
    });

    test('marca cada campo con su error', () {
      final e = validar(
        nombre: 'Juan',
        dni: '123',
        puesto: null,
        entrada: '06:00:00',
        salida: '06:00:00',
        dias: const [1, 2, 3, 4, 5, 6, 7],
        fecha: '2027-06-01',
        foto: false,
      );
      expect(e.keys.toSet(), {
        'nombre',
        'dni',
        'puesto',
        'horas',
        'dias',
        'fecha',
        'foto',
      });
      expect(e['dni'], 'El DNI debe tener 13 dígitos.');
      expect(e['puesto'], 'Elige el puesto.');
      expect(e['foto'], 'Toma la foto del guardia.');
    });
  });

  group('ruta de la foto', () {
    test('alta: <empresa_id>/<uuid>.jpg, sin el nombre del bucket', () {
      final r = rutaFotoAlta(empresaId: empresa, guardiaId: guardia);
      expect(r, '$empresa/$guardia.jpg');
      expect(r.startsWith('guardias/'), isFalse);
    });

    test('foto nueva: <empresa_id>/<guardia_id>-<sufijo>.jpg', () {
      expect(
        rutaFotoNueva(empresaId: empresa, guardiaId: guardia, sufijo: 'v2'),
        '$empresa/$guardia-v2.jpg',
      );
      expect(
        rutaFotoNueva(
          empresaId: empresa,
          guardiaId: guardia,
          sufijo: '20261201',
        ),
        '$empresa/$guardia-20261201.jpg',
      );
    });

    test('el sufijo: minúsculas o números, de 1 a 20', () {
      expect(sufijoValido('v3'), isTrue);
      expect(sufijoValido('a' * 20), isTrue);
      expect(sufijoValido(''), isFalse);
      expect(sufijoValido('a' * 21), isFalse);
      expect(sufijoValido('V3'), isFalse);
      expect(sufijoValido('v-3'), isFalse);
      expect(sufijoValido('v_3'), isFalse);
      expect(
        () =>
            rutaFotoNueva(empresaId: empresa, guardiaId: guardia, sufijo: 'X'),
        throwsArgumentError,
      );
    });

    test('sufijo con fecha y hora de Honduras, distinto en cada cambio', () {
      // 18:30:05.007 UTC = 12:30:05.007 en Honduras (UTC-6).
      final s = sufijoFotoNueva(DateTime.utc(2026, 12, 1, 18, 30, 5, 7));
      expect(s, 'v20261201123005007');
      expect(sufijoValido(s), isTrue);
      final otro = sufijoFotoNueva(DateTime.utc(2026, 12, 1, 18, 30, 5, 8));
      expect(otro, isNot(s));
      // Cruza el día: 03:00 UTC del 2 = 21:00 del 1 en Honduras.
      expect(
        sufijoFotoNueva(DateTime.utc(2026, 12, 2, 3)),
        'v20261201210000000',
      );
    });

    test('hay foto', () {
      expect(hayFoto('$empresa/$guardia-v2.jpg'), isTrue);
      expect(hayFoto(''), isFalse);
      expect(hayFoto(null), isFalse);
      expect(hayFoto('pendiente.jpg'), isFalse);
    });
  });

  group('errores de la base', () {
    test('DNI duplicado y formato', () {
      expect(
        traducirErrorBase(
          '23505',
          'duplicate key value violates unique constraint '
              '"guardias_privado_dni_key"',
        ),
        'Ya existe un guardia con ese DNI.',
      );
      expect(
        traducirErrorBase(
          '23514',
          'new row violates check constraint',
          'guardias_privado_dni_check',
        ),
        'El DNI debe tener 13 dígitos.',
      );
    });

    test('los mensajes propios del servidor pasan tal cual', () {
      expect(
        traducirErrorBase('P0001', 'El DNI debe tener 13 dígitos'),
        'El DNI debe tener 13 dígitos',
      );
      expect(
        traducirErrorBase('42501', 'Solo RRHH puede hacer esto'),
        'Solo RRHH puede hacer esto',
      );
      expect(
        traducirErrorBase('42501', 'permission denied for table guardias'),
        'No tienes permiso para hacer esto.',
      );
    });

    test('cambio de puesto con asistencias ya registradas', () {
      expect(
        mensajeReasignar('Ya hay asistencias registradas desde esa fecha'),
        contains('Elige una fecha "desde" posterior'),
      );
      expect(mensajeReasignar('Otro error'), 'Otro error');
    });
  });

  group('anular carnet', () {
    test('envía p_guardia_id y p_motivo sin espacios a los lados', () {
      expect(paramsAnularCarnet(guardia, '  carnet extraviado  '), {
        'p_guardia_id': guardia,
        'p_motivo': 'carnet extraviado',
      });
    });

    test('motivo de menos de 5 letras no se envía', () {
      expect(
        () => paramsAnularCarnet(guardia, 'robo'),
        throwsA(isA<AvisoUsuario>()),
      );
      expect(
        () => paramsAnularCarnet(guardia, '   abcd   '),
        throwsA(isA<AvisoUsuario>()),
      );
      expect(paramsAnularCarnet(guardia, 'dañado')['p_motivo'], 'dañado');
    });
  });

  group('buscador', () {
    const g = GuardiaResumen(
      id: 'g',
      nombre: 'José Martínez',
      codigoCarnet: 'SGS-0042',
      fotoRuta: '',
      activo: true,
      puesto: 'Banco',
    );

    test('por nombre sin tildes ni mayúsculas, o por código', () {
      expect(coincideGuardia(g, ''), isTrue);
      expect(coincideGuardia(g, 'jose'), isTrue);
      expect(coincideGuardia(g, 'MARTINEZ'), isTrue);
      expect(coincideGuardia(g, 'sgs-0042'), isTrue);
      expect(coincideGuardia(g, '0042'), isTrue);
      expect(coincideGuardia(g, 'pedro'), isFalse);
    });
  });
}
