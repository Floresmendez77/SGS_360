// lib/features/rrhh/planilla_cerrada_page.dart
// Detalle de una planilla cerrada (solo lectura): líneas congeladas.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../monitoreo/comunes.dart';
import 'planilla_service.dart';
import 'planilla_widgets.dart';

class PlanillaCerradaPage extends StatefulWidget {
  final PlanillaCerrada planilla;

  const PlanillaCerradaPage({super.key, required this.planilla});

  @override
  State<PlanillaCerradaPage> createState() => _PlanillaCerradaPageState();
}

class _PlanillaCerradaPageState extends State<PlanillaCerradaPage> {
  final _servicio = const PlanillaService();
  List<LineaPlanilla>? _lineas;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    try {
      final l = await _servicio.lineasDePlanilla(widget.planilla.id);
      if (mounted) setState(() => _lineas = l);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.planilla;
    final lineas = _lineas;
    return Scaffold(
      appBar: AppBar(
        title: Text('Planilla ${fechaCorta(p.desde)} – ${fechaCorta(p.hasta)}'),
      ),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.lock),
                title: const Text('Planilla cerrada (solo lectura)'),
                subtitle: Text(
                  p.cerradaEn == null
                      ? 'Asistencias congeladas'
                      : 'Cerrada el ${momentoHonduras(p.cerradaEn!)} · '
                            'asistencias congeladas',
                ),
              ),
            ),
            const AyudaPlanilla(),
            if (_error != null) CajaError(_error!, alReintentar: _cargar),
            if (lineas == null && _error == null)
              const LinearProgressIndicator(),
            if (lineas != null) ...[
              TotalesPlanillaCard(totalesPlanilla(lineas)),
              if (lineas.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Esta planilla no tiene líneas.'),
                ),
              for (final l in lineas) LineaPlanillaCard(l),
            ],
          ],
        ),
      ),
    );
  }
}
