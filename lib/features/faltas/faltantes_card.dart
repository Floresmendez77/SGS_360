// lib/features/faltas/faltantes_card.dart
// Tarjeta de Gerencia "Faltantes de hoy": total de guardias que faltan y
// la lista por puesto con el mensaje del servidor (sin nombres de
// guardias). "Compartir por WhatsApp" y acceso a "Faltas del período".
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/exportar.dart';
import '../../core/fecha_honduras.dart';
import '../../core/tema.dart';
import '../monitoreo/comunes.dart';
import 'faltas_periodo_page.dart';
import 'faltas_service.dart';

class FaltantesCard extends StatefulWidget {
  const FaltantesCard({super.key});

  @override
  State<FaltantesCard> createState() => _FaltantesCardState();
}

class _FaltantesCardState extends State<FaltantesCard> {
  final _servicio = const FaltasService();
  late final String _hoy = hoyHonduras();
  List<Faltante>? _lista;
  bool _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final l = await _servicio.faltantes(_hoy);
      if (mounted) setState(() => _lista = l);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _compartir() async {
    final l = _lista;
    if (l == null) return;
    try {
      await compartirTexto(textoWhatsappFaltantes(_hoy, l));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(mensajeDeError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final est = context.estados;
    final l = _lista;
    final puestos = l == null ? const <Faltante>[] : conFaltantes(l);
    final total = l == null ? 0 : totalFaltantes(l);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Faltantes de hoy · ${fechaCorta(_hoy)}',
                    style: tema.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Actualizar',
                  onPressed: _cargando ? null : _cargar,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            if (_cargando) const LinearProgressIndicator(),
            if (_error != null) CajaError(_error!, alReintentar: _cargar),
            if (l != null && _error == null) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '$total',
                    style: tema.textTheme.displaySmall?.copyWith(
                      color: total > 0 ? est.alerta : est.ok,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(total == 1 ? 'guardia falta' : 'guardias faltan'),
                ],
              ),
              const SizedBox(height: 4),
              if (puestos.isEmpty)
                const Text('No faltan guardias en ningún puesto.')
              else
                for (final f in puestos)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.person_off, size: 18, color: est.alerta),
                        const SizedBox(width: 8),
                        Expanded(child: Text(f.linea)),
                      ],
                    ),
                  ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.end,
              children: [
                FilledButton.tonalIcon(
                  onPressed: l == null ? null : _compartir,
                  icon: const Icon(Icons.share),
                  label: const Text('Compartir por WhatsApp'),
                ),
                TextButton.icon(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => const FaltasPeriodoPage(),
                    ),
                  ),
                  icon: const Icon(Icons.event_busy),
                  label: const Text('Faltas del período'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
