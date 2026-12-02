// lib/features/supervisores/cumplimiento_card.dart
// Tarjeta de Gerencia "Cumplimiento de supervisores" de hoy: a tiempo,
// tarde y sin visita, con enlace al detalle de las paradas.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import 'supervisores_service.dart';
import 'supervisores_widgets.dart';

class CumplimientoSupervisoresCard extends StatefulWidget {
  const CumplimientoSupervisoresCard({super.key});

  @override
  State<CumplimientoSupervisoresCard> createState() =>
      _CumplimientoSupervisoresCardState();
}

class _CumplimientoSupervisoresCardState
    extends State<CumplimientoSupervisoresCard> {
  final _servicio = const SupervisoresService();
  late final String _hoy = hoyHonduras();
  ({int aTiempo, int tarde, int sinVisita, int pendientes})? _conteo;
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
      final l = await _servicio.llegadas(desde: _hoy, hasta: _hoy);
      if (mounted) setState(() => _conteo = contarSituaciones(l));
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _detalle() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LlegadasPage(
          titulo: 'Supervisores de hoy',
          desde: _hoy,
          hasta: _hoy,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final c = _conteo;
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
                    'Cumplimiento de supervisores · ${fechaCorta(_hoy)}',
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
            if (_error != null)
              Text(_error!, style: TextStyle(color: tema.colorScheme.error)),
            if (c != null && _error == null) ...[
              const SizedBox(height: 8),
              ContadoresSituacion(
                aTiempo: c.aTiempo,
                tarde: c.tarde,
                sinVisita: c.sinVisita,
              ),
              if (c.pendientes > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('${c.pendientes} parada(s) todavía pendientes.'),
                ),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _detalle,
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
