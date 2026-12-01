// lib/features/auth/titulo_panel.dart
// Título de la barra superior de los paneles: logo pequeño, sección y
// nombre del usuario con su rol.
import 'package:material_ui/material_ui.dart';

import '../../core/marca.dart';
import 'auth_service.dart';

class TituloPanel extends StatelessWidget {
  final String seccion;
  final Perfil perfil;

  const TituloPanel({super.key, required this.seccion, required this.perfil});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final color =
        tema.appBarTheme.foregroundColor ?? tema.colorScheme.onSurface;
    return Row(
      children: [
        const LogoSgs(tamano: 36),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                seccion,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tema.textTheme.titleMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '${perfil.nombreCompleto} · ${perfil.rolLegible}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tema.textTheme.bodySmall?.copyWith(
                  color: color.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
