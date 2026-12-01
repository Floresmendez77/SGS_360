// lib/features/auth/boton_salir.dart
// Botón de cerrar sesión para las barras superiores.
import 'package:material_ui/material_ui.dart';

import 'auth_service.dart';

class BotonSalir extends StatelessWidget {
  const BotonSalir({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Cerrar sesión',
      icon: const Icon(Icons.logout),
      onPressed: () async {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Cerrar sesión'),
            content: const Text('¿Quieres cerrar tu sesión?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Cerrar sesión'),
              ),
            ],
          ),
        );
        if (ok != true || !context.mounted) return;
        // Volver a la raíz para que no queden pantallas abiertas encima del login.
        Navigator.of(context).popUntil((r) => r.isFirst);
        await AuthService.instancia.salir();
      },
    );
  }
}
