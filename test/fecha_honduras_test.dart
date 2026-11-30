import 'package:flutter_test/flutter_test.dart';
import 'package:sgs_controlador_360/core/fecha_honduras.dart';
import 'package:sgs_controlador_360/features/auth/auth_service.dart';

void main() {
  group('fecha de Honduras (UTC-6)', () {
    test('antes de las 06:00 UTC todavía es el día anterior', () {
      expect(hoyHonduras(DateTime.utc(2026, 12, 1, 5, 59)), '2026-11-30');
    });

    test('desde las 06:00 UTC ya es el día nuevo', () {
      expect(hoyHonduras(DateTime.utc(2026, 12, 1, 6, 0)), '2026-12-01');
    });

    test('hora de llegada se muestra en hora de Honduras', () {
      expect(horaHonduras(DateTime.utc(2026, 11, 30, 14, 5)), '08:05');
    });

    test('rango UTC del día de Honduras', () {
      final r = rangoUtcDeHoy(DateTime.utc(2026, 12, 1, 3, 0));
      expect(r.desde, '2026-11-30T06:00:00.000Z');
      expect(r.hasta, '2026-12-01T06:00:00.000Z');
    });
  });

  test('correo sintético: código en minúsculas + @sgs.local', () {
    expect(AuthService.correoDeCodigo('  SUP001 '), 'sup001@sgs.local');
  });
}
