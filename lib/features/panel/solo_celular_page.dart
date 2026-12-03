// lib/features/panel/solo_celular_page.dart
// Pantalla amable para el supervisor y el jefe regional cuando entran desde
// la web: su trabajo necesita GPS, cámara y QR, así que va en el celular.
import 'package:material_ui/material_ui.dart';

import '../../core/marca.dart';
import '../auth/auth_service.dart';
import '../auth/boton_salir.dart';

class SoloCelularPage extends StatelessWidget {
  final Perfil perfil;

  const SoloCelularPage({super.key, required this.perfil});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const LogoSgs(tamano: 88),
                    const SizedBox(height: 24),
                    Icon(
                      Icons.phone_android,
                      size: 48,
                      color: tema.colorScheme.primary,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Este rol trabaja desde la app del celular',
                      textAlign: TextAlign.center,
                      style: tema.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Hola, ${perfil.nombreCompleto}. Como '
                      '${perfil.rolLegible.toLowerCase()} necesitas el GPS, '
                      'la cámara y el lector de QR del teléfono. Abre la '
                      'app SGS 360 en tu celular para continuar.',
                      textAlign: TextAlign.center,
                      style: tema.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 28),
                    FilledButton.icon(
                      autofocus: true,
                      onPressed: () => confirmarSalir(context),
                      icon: const Icon(Icons.logout),
                      label: const Text('Cerrar sesión'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
