// lib/features/auth/boton_salir.dart
// Botón de cerrar sesión para las barras superiores (y la función que
// también usa el menú lateral de escritorio).
import 'package:material_ui/material_ui.dart';

import 'auth_service.dart';

/// Pregunta y, si confirma, cierra la sesión.
Future<void> confirmarSalir(BuildContext context) async {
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
          autofocus: true,
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Cerrar sesión'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  // Volver a la raíz para que no queden pantallas abiertas encima del login.
  Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
  await AuthService.instancia.salir();
}

class BotonSalir extends StatelessWidget {
  const BotonSalir({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Cerrar sesión',
      icon: const Icon(Icons.logout),
      onPressed: () => confirmarSalir(context),
    );
  }
}
