// lib/features/supervisores/puntualidad_tab.dart
// Pestaña "Supervisores" de RRHH: puntualidad_supervisores en un rango (por
// defecto el mes actual, del día 1 a hoy; máximo 62 días). Ordenado de
// menor a mayor cumplimiento. Al tocar un supervisor se abren sus paradas.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/responsivo.dart';
import '../../core/tema.dart';
import '../monitoreo/comunes.dart';
import 'supervisores_service.dart';
import 'supervisores_widgets.dart';

class PuntualidadTab extends StatefulWidget {
  const PuntualidadTab({super.key});

  @override
  State<PuntualidadTab> createState() => _PuntualidadTabState();
}

class _PuntualidadTabState extends State<PuntualidadTab>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const SupervisoresService();

  late final String _hoy = hoyHonduras();
  late String _desde = rangoMesActual(_hoy).desde;
  late String _hasta = rangoMesActual(_hoy).hasta;
  List<PuntualidadSupervisor> _lista = [];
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
      final r = await _servicio.puntualidad(desde: _desde, hasta: _hasta);
      if (mounted) setState(() => _lista = r);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _elegirRango() async {
    final hoy = DateTime.parse(_hoy);
    final r = await showDateRangePicker(
      context: context,
      firstDate: hoy.subtract(const Duration(days: 365)),
      lastDate: hoy.add(const Duration(days: maxDiasProgramarRuta)),
      initialDateRange: DateTimeRange(
        start: DateTime.parse(_desde),
        end: DateTime.parse(_hasta),
      ),
      helpText: 'Rango (máximo $maxDiasRangoSupervisores días)',
    );
    if (r == null || !mounted) return;
    final desde = textoDeFecha(r.start), hasta = textoDeFecha(r.end);
    final error = validarRango(desde, hasta);
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    setState(() {
      _desde = desde;
      _hasta = hasta;
    });
    await _cargar();
  }

  void _abrir(PuntualidadSupervisor s) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LlegadasPage(
          titulo: s.supervisorNombre,
          desde: _desde,
          hasta: _hasta,
          supervisorId: s.supervisorId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          OutlinedButton.icon(
            onPressed: _cargando ? null : _elegirRango,
            icon: const Icon(Icons.date_range),
            label: Text('${fechaCorta(_desde)} – ${fechaCorta(_hasta)}'),
          ),
          const SizedBox(height: 8),
          if (_cargando) const LinearProgressIndicator(),
          if (_error != null) CajaError(_error!, alReintentar: _cargar),
          if (!_cargando && _error == null)
            Padding(
              padding: const EdgeInsets.all(4),
              child: Text(
                _lista.isEmpty
                    ? 'No hay paradas programadas en ese rango.'
                    : '${_lista.length} supervisor(es) · de menor a mayor '
                          'cumplimiento',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          CuadriculaTarjetas(
            espacio: 8,
            children: [for (final s in _lista) _tarjeta(context, s)],
          ),
        ],
      ),
    );
  }

  Widget _tarjeta(BuildContext context, PuntualidadSupervisor s) {
    final tema = Theme.of(context);
    final est = context.estados;
    final pct = s.cumplimientoPct;
    final color = pct == null
        ? est.neutro
        : pct >= 90
        ? est.ok
        : pct >= 70
        ? est.tarde
        : est.alerta;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _abrir(s),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.codigoEmpleado.isEmpty
                          ? s.supervisorNombre
                          : '${s.supervisorNombre} (${s.codigoEmpleado})',
                      style: tema.textTheme.titleMedium,
                    ),
                  ),
                  Text(
                    s.textoCumplimiento,
                    style: tema.textTheme.titleLarge?.copyWith(color: color),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: s.fraccion,
                  minHeight: 8,
                  color: color,
                  backgroundColor: est.neutroFondo,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Paradas ${s.paradas} · A tiempo ${s.aTiempo} · '
                'Tarde ${s.tardes} · Sin visita ${s.sinVisita}'
                '${s.pendientes > 0 ? ' · Pendientes ${s.pendientes}' : ''}',
              ),
              Text(
                'Minutos tarde: ${s.minutosTardeTotal} · Visitas completas '
                '${s.visitasCompletas} / incompletas ${s.visitasIncompletas}',
                style: tema.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
