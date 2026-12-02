// lib/features/reportes/reportes_jefes_tab.dart
// Pestaña "Reportes de jefes" de Monitoreo y jefe_operaciones: reportes del
// día con selector de fecha, filtro por tipo y por jefe, y detalle al tocar.
// ReportesDelDiaPage es la misma lista en pantalla aparte (se abre desde
// una alerta 'reporte_jefe').
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../monitoreo/comunes.dart';
import 'reportes_service.dart';
import 'reportes_widgets.dart';

class ReportesJefesTab extends StatefulWidget {
  final String? fechaInicial;

  const ReportesJefesTab({super.key, this.fechaInicial});

  @override
  State<ReportesJefesTab> createState() => _ReportesJefesTabState();
}

class _ReportesJefesTabState extends State<ReportesJefesTab>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const ReportesService();
  late final String _hoy = hoyHonduras();
  late String _fecha = widget.fechaInicial ?? _hoy;
  List<ReporteJefe> _lista = [];
  bool _cargando = true;
  String? _error;
  final _tipos = <String>{};
  String? _jefeId;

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
      if (!mounted) return;
      setState(() {
        _lista = l;
        if (_jefeId != null && !l.any((r) => r.jefeId == _jefeId)) {
          _jefeId = null;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final visibles = filtrarReportes(_lista, tipos: _tipos, jefeId: _jefeId);
    final jefes = jefesDeReportes(_lista);
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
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
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final t in tiposReporte)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text(nombreTipoReporte(t)),
                      selected: _tipos.contains(t),
                      onSelected: (v) => setState(() {
                        if (v) {
                          _tipos.add(t);
                        } else {
                          _tipos.remove(t);
                        }
                      }),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String?>(
            key: ValueKey('jefe-$_fecha-${jefes.length}'),
            initialValue: _jefeId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Jefe regional',
              border: OutlineInputBorder(),
            ),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('Todos'),
              ),
              for (final j in jefes)
                DropdownMenuItem<String?>(value: j.id, child: Text(j.nombre)),
            ],
            onChanged: (v) => setState(() => _jefeId = v),
          ),
          const SizedBox(height: 8),
          if (_cargando) const LinearProgressIndicator(),
          if (_error != null) CajaError(_error!, alReintentar: _cargar),
          if (!_cargando && _error == null)
            Padding(
              padding: const EdgeInsets.all(4),
              child: Text(
                visibles.isEmpty
                    ? (_lista.isEmpty
                          ? 'No hay reportes en esa fecha.'
                          : 'No hay reportes con esos filtros.')
                    : '${visibles.length} reporte(s)',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          for (final r in visibles)
            FilaReporte(
              reporte: r,
              mostrarJefe: true,
              alTocar: () => mostrarDetalleReporte(context, r),
            ),
        ],
      ),
    );
  }
}

/// Reportes de jefes de un día, en pantalla aparte.
class ReportesDelDiaPage extends StatelessWidget {
  final String fecha;

  const ReportesDelDiaPage({super.key, required this.fecha});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reportes de jefes')),
      body: ReportesJefesTab(fechaInicial: fecha),
    );
  }
}
