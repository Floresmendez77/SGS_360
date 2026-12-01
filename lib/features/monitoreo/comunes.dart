// lib/features/monitoreo/comunes.dart
// Piezas visuales compartidas del panel de monitoreo.
import 'package:material_ui/material_ui.dart';

/// Caja roja con un mensaje de error (ya traducido con errores.dart).
class CajaError extends StatelessWidget {
  final String texto;
  final VoidCallback? alReintentar;

  const CajaError(this.texto, {super.key, this.alReintentar});

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Card(
      color: esquema.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(texto, style: TextStyle(color: esquema.onErrorContainer)),
            if (alReintentar != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: alReintentar,
                  child: const Text('Reintentar'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Avisos visibles cuando el servidor no devolvió datos esperados
/// (por ejemplo, nombres bloqueados por RLS). No se ocultan.
class AvisosDatos extends StatelessWidget {
  final List<String> avisos;

  const AvisosDatos(this.avisos, {super.key});

  @override
  Widget build(BuildContext context) {
    if (avisos.isEmpty) return const SizedBox.shrink();
    final esquema = Theme.of(context).colorScheme;
    return Card(
      color: esquema.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final a in avisos)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 18,
                      color: esquema.onTertiaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        a,
                        style: TextStyle(color: esquema.onTertiaryContainer),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
