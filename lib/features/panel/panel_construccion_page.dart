// lib/features/panel/panel_construccion_page.dart
// Pantalla provisional para los roles que aún no tienen panel
// (jefe_regional).
import 'package:material_ui/material_ui.dart';

import '../auth/auth_service.dart';
import '../auth/boton_salir.dart';
import '../auth/titulo_panel.dart';

class PanelConstruccionPage extends StatelessWidget {
  final Perfil perfil;

  const PanelConstruccionPage({super.key, required this.perfil});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: TituloPanel(seccion: 'SGS Controlador 360', perfil: perfil),
        actions: const [BotonSalir()],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.construction,
                size: 64,
                color: tema.colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                'Panel en construcción',
                style: tema.textTheme.headlineSmall,
              ),
              const SizedBox(height: 16),
              Text(
                perfil.nombreCompleto,
                textAlign: TextAlign.center,
                style: tema.textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text('Rol: ${perfil.rolLegible}'),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: () => AuthService.instancia.salir(),
                icon: const Icon(Icons.logout),
                label: const Text('Cerrar sesión'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
