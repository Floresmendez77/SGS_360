// lib/features/bajas/bajas_mes_card.dart
// Tarjeta "Bajas del mes" (gerencia, pestaña Hoy): total del mes en curso y
// desglose por región (bajas_resumen). Tocarla abre la pantalla de Bajas.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../monitoreo/comunes.dart';
import 'bajas_page.dart';
import 'bajas_service.dart';

class BajasMesCard extends StatefulWidget {
  final String rol;

  const BajasMesCard({super.key, this.rol = 'gerencia'});

  @override
  State<BajasMesCard> createState() => _BajasMesCardState();
}

class _BajasMesCardState extends State<BajasMesCard> {
  List<ResumenBajasRegion>? _resumen;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    try {
      final m = mesEnCurso();
      final r = await const BajasService().resumen(
        desde: m.desde,
        hasta: m.hasta,
      );
      if (mounted) setState(() => _resumen = r);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final r = _resumen;
    final total = r == null ? null : totalResumenBajas(r);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => BajasPage(rol: widget.rol)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.person_remove),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Bajas del mes',
                      style: tema.textTheme.titleMedium,
                    ),
                  ),
                  if (total != null)
                    Text('${total.total}', style: tema.textTheme.headlineSmall),
                  const Icon(Icons.chevron_right),
                ],
              ),
              if (_error != null) CajaError(_error!, alReintentar: _cargar),
              if (r == null && _error == null) const LinearProgressIndicator(),
              if (total != null) ...[
                Text(
                  'Automáticas ${total.automaticas} · Manuales '
                  '${total.manuales} · Reactivadas ${total.reactivadas}',
                  style: tema.textTheme.bodySmall,
                ),
                const SizedBox(height: 4),
                if (r!.isEmpty) const Text('Sin bajas este mes.'),
                for (final x in r)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Expanded(child: Text(x.regionNombre)),
                        Text('${x.total}', style: tema.textTheme.titleSmall),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
