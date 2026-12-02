// lib/features/reportes/mis_reportes_tab.dart
// Pestaña "Reportes" del jefe regional: botón "Nuevo reporte" y sus
// reportes del día (hoy por defecto) con selector de fecha.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../auth/auth_service.dart';
import '../monitoreo/comunes.dart';
import 'nuevo_reporte_page.dart';
import 'reportes_service.dart';
import 'reportes_widgets.dart';

class MisReportesTab extends StatefulWidget {
  final Perfil perfil;

  const MisReportesTab({super.key, required this.perfil});

  @override
  State<MisReportesTab> createState() => _MisReportesTabState();
}

class _MisReportesTabState extends State<MisReportesTab>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const ReportesService();
  late final String _hoy = hoyHonduras();
  late String _fecha = _hoy;
  List<ReporteJefe> _lista = [];
  bool _cargando = true;
  String? _error;

  @override
  bool get wantKeepAlive => true;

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
      final l = await _servicio.listar(desde: _fecha, hasta: _fecha);
      if (mounted) setState(() => _lista = l);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _nuevo() async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => NuevoReportePage(regionId: widget.perfil.regionId),
      ),
    );
    if (ok != true || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Reporte enviado.')));
    if (_fecha != _hoy) setState(() => _fecha = _hoy);
    await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          FilledButton.icon(
            onPressed: _nuevo,
            icon: const Icon(Icons.edit_note),
            label: const Text('Nuevo reporte'),
          ),
          const SizedBox(height: 8),
          SelectorFecha(
            fecha: _fecha,
            hoy: _hoy,
            habilitado: !_cargando,
            alCambiar: (f) {
              setState(() => _fecha = f);
              _cargar();
            },
          ),
          const SizedBox(height: 8),
          if (_cargando) const LinearProgressIndicator(),
          if (_error != null) CajaError(_error!, alReintentar: _cargar),
          if (!_cargando && _error == null && _lista.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'No hay reportes en esa fecha.',
                textAlign: TextAlign.center,
              ),
            ),
          for (final r in _lista)
            FilaReporte(
              reporte: r,
              alTocar: () => mostrarDetalleReporte(context, r),
            ),
        ],
      ),
    );
  }
}
