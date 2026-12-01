// Pruebas visuales básicas del tema: el login y el encabezado de panel no se
// desbordan en un teléfono pequeño (320 x 568).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sgs_controlador_360/core/tema.dart';
import 'package:sgs_controlador_360/features/auth/auth_service.dart';
import 'package:sgs_controlador_360/features/auth/login_page.dart';
import 'package:sgs_controlador_360/features/auth/titulo_panel.dart';

void main() {
  Future<void> pantallaPequena(WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('login sin desborde en teléfono pequeño', (tester) async {
    await pantallaPequena(tester);
    await tester.pumpWidget(
      MaterialApp(theme: temaClaro(), home: const LoginPage()),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('SGS Controlador 360'), findsOneWidget);
  });

  testWidgets('encabezado de panel con nombre largo', (tester) async {
    await pantallaPequena(tester);
    const perfil = Perfil(
      nombreCompleto: 'María Fernanda Rodríguez Hernández de la Cruz',
      rol: 'jefe_operaciones',
      regionId: null,
      activo: true,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: temaClaro(),
        home: Scaffold(
          appBar: AppBar(
            title: const TituloPanel(seccion: 'Monitoreo', perfil: perfil),
            actions: [
              IconButton(onPressed: () {}, icon: const Icon(Icons.logout)),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  test('colores de estado en tema claro y oscuro', () {
    expect(temaClaro().extension<ColoresEstado>(), ColoresEstado.claro);
    expect(temaOscuro().extension<ColoresEstado>(), ColoresEstado.oscuro);
  });
}
