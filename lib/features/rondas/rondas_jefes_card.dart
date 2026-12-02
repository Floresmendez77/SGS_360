// lib/features/rondas/rondas_jefes_card.dart
// Tarjeta de Gerencia "Rondas de jefes regionales" de hoy: completas,
// incompletas, sin ronda y pendientes, con enlace a la lista del día.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../monitoreo/comunes.dart';
import 'rondas_service.dart';
import 'rondas_widgets.dart';

class RondasJefesCard extends StatefulWidget {
  const RondasJefesCard({super.key});

  @override
  State<RondasJefesCard> createState() => _RondasJefesCardState();
}

class _RondasJefesCardState extends State<RondasJefesCard> {
  final _servicio = const RondasService();
  late final String _hoy = hoyHonduras();
  List<ParadaRonda>? _lista;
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
      final l = await _servicio.rondasDelDia(_hoy);
      if (mounted) setState(() => _lista = l);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _detalle() {
    final l = _lista ?? const <ParadaRonda>[];
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text('Rondas de hoy · ${fechaCorta(_hoy)}')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
            children: [
              if (l.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No hay rondas programadas para hoy.'),
                ),
              for (final r in l) FilaRonda(ronda: r),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final l = _lista;
    final enCurso = l == null ? 0 : contarRondas(l).enCurso;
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
                    'Rondas de jefes regionales · ${fechaCorta(_hoy)}',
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
              const SizedBox(height: 8),
              ContadoresRonda(rondas: l, mostrarEnCurso: false),
              if (enCurso > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('$enCurso ronda(s) en curso ahora.'),
                ),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: l == null ? null : _detalle,
                icon: const Icon(Icons.chevron_right),
                label: const Text('Ver detalle'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
