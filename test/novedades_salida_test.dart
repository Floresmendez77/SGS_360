import 'package:flutter_test/flutter_test.dart';
import 'package:sgs_controlador_360/features/supervisor/lista_service.dart';
import 'package:sgs_controlador_360/features/supervisor/novedades_service.dart';
import 'package:sgs_controlador_360/features/supervisor/ruta_service.dart';

GuardiaEnLista guardia({
  required String id,
  EstadoAsistencia estado = EstadoAsistencia.pendiente,
  String entrada = '06:00:00',
  String salida = '18:00:00',
  List<int> diasLibres = const [],
}) => GuardiaEnLista(
  asignacionId: id,
  nombre: 'Guardia $id',
  fotoRuta: 'pendiente.jpg',
  horaEntrada: entrada,
  horaSalida: salida,
  diasLibres: diasLibres,
  estado: estado,
  minutosTarde: 0,
  sinCarnet: false,
);

void main() {
  group('validarTextoNovedad', () {
    test('menos de 5 letras (sin contar espacios de los lados) no sirve', () {
      expect(validarTextoNovedad(''), isNotNull);
      expect(validarTextoNovedad('   hola   '), isNotNull);
    });

    test('5 letras o más sirve', () {
      expect(validarTextoNovedad('  hola!  '), isNull);
      expect(validarTextoNovedad('Portón dañado'), isNull);
    });

    test('más de 2000 letras no sirve', () {
      expect(validarTextoNovedad('a' * 2000), isNull);
      expect(validarTextoNovedad('a' * 2001), isNotNull);
    });
  });

  group('contarSinMarcar', () {
    // Martes 1/dic/2026, 10:00 en Honduras (16:00 UTC).
    final ahora = DateTime.utc(2026, 12, 1, 16);

    test('cuenta solo pendientes en turno y sin día libre', () {
      final lista = [
        guardia(id: '1'), // pendiente, en turno -> cuenta
        guardia(id: '2'), // pendiente, en turno -> cuenta
        guardia(id: '3', estado: EstadoAsistencia.presente),
        guardia(id: '4', estado: EstadoAsistencia.tardo),
        guardia(id: '5', estado: EstadoAsistencia.ausente),
        guardia(id: '6', entrada: '18:00:00', salida: '06:00:00'), // fuera
        guardia(id: '7', diasLibres: [2]), // martes libre
      ];
      expect(contarSinMarcar(lista, ahora), 2);
    });

    test('lista vacía o todos marcados = 0', () {
      expect(contarSinMarcar([], ahora), 0);
      expect(
        contarSinMarcar([
          guardia(id: '1', estado: EstadoAsistencia.presente),
        ], ahora),
        0,
      );
    });

    test('turno nocturno cuenta de madrugada', () {
      // 02:00 en Honduras = 08:00 UTC (martes)
      final madrugada = DateTime.utc(2026, 12, 1, 8);
      expect(
        contarSinMarcar([
          guardia(id: '1', entrada: '18:00:00', salida: '06:00:00'),
        ], madrugada),
        1,
      );
    });
  });

  test('momentoDeFila toma la columna de fecha que exista', () {
    expect(
      momentoDeFila({'created_at': '2026-12-01T14:05:00+00:00'}),
      DateTime.utc(2026, 12, 1, 14, 5),
    );
    expect(momentoDeFila({'texto': 'x'}), isNull);
  });

  group('ResultadoVisita.detalles', () {
    test('incompleta por estadía corta y salida lejos', () {
      const r = ResultadoVisita(
        estado: 'incompleta',
        minutosPermanencia: 8,
        tiempoMinimoMinutos: 15,
        distanciaSalidaMetros: 250.4,
        radioMetros: 100,
      );
      expect(r.titulo, 'Visita INCOMPLETA');
      expect(r.detalles.map((d) => d.texto), [
        'Estuviste 8 min (mínimo 15)',
        'Saliste a 250 m del puesto (máximo 100 m)',
      ]);
      expect(r.detalles.map((d) => d.cumple), [false, false]);
    });

    test('completa: todo dentro de los límites', () {
      const r = ResultadoVisita(
        estado: 'completa',
        minutosPermanencia: 20,
        tiempoMinimoMinutos: 15,
        distanciaSalidaMetros: 30,
        radioMetros: 100,
      );
      expect(r.titulo, 'Visita completa');
      expect(r.detalles.every((d) => d.cumple), isTrue);
    });

    test('sin datos no inventa líneas', () {
      const r = ResultadoVisita(
        estado: 'incompleta',
        minutosPermanencia: null,
        tiempoMinimoMinutos: 15,
        distanciaSalidaMetros: null,
        radioMetros: 100,
      );
      expect(r.detalles, isEmpty);
    });
  });
}
