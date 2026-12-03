// lib/features/rondas/rondas_tab.dart
// Pestaña "Rondas" de Monitoreo y jefe_operaciones: rondas del día con
// selector de fecha, contadores, "Programar ronda" y "Puntos de control".
// Al tocar una parada se abre su progreso por punto.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/responsivo.dart';
import '../monitoreo/comunes.dart';
import 'programar_ronda_page.dart';
import 'puntos_control_page.dart';
import 'ronda_detalle_page.dart';
import 'rondas_service.dart';
import 'rondas_widgets.dart';

class RondasTab extends StatefulWidget {
  const RondasTab({super.key});

  @override
  State<RondasTab> createState() => _RondasTabState();
}

class _RondasTabState extends State<RondasTab>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const RondasService();

  late final String _hoy = hoyHonduras();
  late String _fecha = _hoy;
  List<ParadaRonda> _lista = [];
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
      final r = await _servicio.rondasDelDia(_fecha);
      if (mounted) setState(() => _lista = r);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _elegirFecha() async {
    final hoy = DateTime.parse(_hoy);
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(_fecha),
      firstDate: hoy.subtract(const Duration(days: maxDiasAtrasRondas)),
      lastDate: hoy.add(const Duration(days: maxDiasAdelanteRondas)),
      helpText: 'Fecha de las rondas',
    );
    if (d == null || !mounted) return;
    final f = textoDeFecha(d);
    if (f == _fecha) return;
    setState(() => _fecha = f);
    await _cargar();
  }

  Future<void> _programar() async {
    final fecha = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => ProgramarRondaPage(hoy: _hoy)),
    );
    if (fecha == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Ronda programada para el ${fechaCorta(fecha)}.')),
    );
    if (fecha == _fecha) await _cargar();
  }

  void _puntos() {
    Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const PuntosControlPage()));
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
            onPressed: _cargando ? null : _elegirFecha,
            icon: const Icon(Icons.event),
            label: Text(
              _fecha == _hoy
                  ? 'Hoy · ${fechaCorta(_fecha)}'
                  : fechaCorta(_fecha),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _programar,
                  icon: const Icon(Icons.add_location_alt_outlined),
                  label: const Text('Programar ronda'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _puntos,
                  icon: const Icon(Icons.qr_code_2),
                  label: const Text('Puntos de control'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ContadoresRonda(rondas: _lista),
          if (_cargando) const LinearProgressIndicator(),
          if (_error != null) CajaError(_error!, alReintentar: _cargar),
          if (!_cargando && _error == null && _lista.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'No hay rondas programadas para esa fecha.',
                textAlign: TextAlign.center,
              ),
            ),
          CuadriculaTarjetas(
            espacio: 8,
            children: [
              for (final r in _lista)
                FilaRonda(
                  ronda: r,
                  alTocar: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => RondaDetallePage(ronda: r),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
