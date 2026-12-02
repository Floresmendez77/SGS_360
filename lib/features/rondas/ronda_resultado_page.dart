// lib/features/rondas/ronda_resultado_page.dart
// Resultado de una ronda terminada: completa o incompleta (lo decide el
// servidor), puntos escaneados, minutos y botón "Volver".
import 'package:material_ui/material_ui.dart';

import '../../core/tema.dart';
import 'rondas_service.dart';

class RondaResultadoPage extends StatelessWidget {
  final ResultadoRonda resultado;

  const RondaResultadoPage({super.key, required this.resultado});

  @override
  Widget build(BuildContext context) {
    final r = resultado;
    final tema = Theme.of(context);
    final est = context.estados;
    final color = r.completa ? est.ok : est.tarde;
    final fondo = r.completa ? est.okFondo : est.tardeFondo;
    final texto = r.completa ? est.okTexto : est.tardeTexto;
    final total = r.total, esc = r.escaneados, min = r.minutos;
    final req = r.minutosRequeridos;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Resultado de la ronda'),
        automaticallyImplyLeading: false,
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Icon(
            r.completa ? Icons.verified : Icons.warning_amber,
            size: 96,
            color: color,
          ),
          const SizedBox(height: 12),
          Card(
            color: fondo,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                r.completa ? 'Ronda completa' : 'Ronda INCOMPLETA',
                textAlign: TextAlign.center,
                style: tema.textTheme.headlineSmall?.copyWith(color: texto),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            r.puestoNombre,
            textAlign: TextAlign.center,
            style: tema.textTheme.titleMedium,
          ),
          const SizedBox(height: 16),
          ListTile(
            leading: const Icon(Icons.qr_code_2),
            title: const Text('Puntos escaneados'),
            trailing: Text(
              esc == null || total == null ? '—' : textoPuntos(esc, total),
              style: tema.textTheme.titleMedium,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.timer_outlined),
            title: const Text('Minutos de ronda'),
            trailing: Text(
              min == null
                  ? '—'
                  : req == null
                  ? '${min.floor()} min'
                  : '${min.floor()} min (mínimo $req)',
              style: tema.textTheme.titleMedium,
            ),
          ),
          if (esc == null)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text(
                'La ronda se terminó, pero no se pudieron leer los detalles. '
                'Los verás en la lista de hoy.',
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Volver'),
          ),
        ),
      ),
    );
  }
}
