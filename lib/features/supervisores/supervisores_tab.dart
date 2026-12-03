// lib/features/supervisores/supervisores_tab.dart
// Pestaña "Supervisores" de Monitoreo: paradas del día (hoy por defecto,
// hasta 45 días atrás) con hora esperada, llegada y chip de situación;
// contadores arriba y botón "Programar ruta".
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/responsivo.dart';
import '../dotacion/dotacion_widgets.dart' show SelectorFechaDotacion;
import '../monitoreo/comunes.dart';
import 'programar_ruta_page.dart';
import 'supervisores_service.dart';
import 'supervisores_widgets.dart';

class SupervisoresTab extends StatefulWidget {
  const SupervisoresTab({super.key});

  @override
  State<SupervisoresTab> createState() => _SupervisoresTabState();
}

class _SupervisoresTabState extends State<SupervisoresTab>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const SupervisoresService();

  late final String _hoy = hoyHonduras();
  late String _fecha = _hoy;
  List<LlegadaSupervisor> _lista = [];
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
      final r = await _servicio.llegadas(desde: _fecha, hasta: _fecha);
      if (mounted) setState(() => _lista = r);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _programar() async {
    final fecha = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => ProgramarRutaPage(hoy: _hoy)),
    );
    if (fecha == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Parada guardada para el ${fechaCorta(fecha)}.')),
    );
    if (fecha == _fecha) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = contarSituaciones(_lista);
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: SelectorFechaDotacion(
                  fecha: _fecha,
                  hoy: _hoy,
                  habilitado: !_cargando,
                  alCambiar: (f) {
                    setState(() => _fecha = f);
                    _cargar();
                  },
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: _programar,
                icon: const Icon(Icons.add_road),
                label: const Text('Programar ruta'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ContadoresSituacion(
            aTiempo: c.aTiempo,
            tarde: c.tarde,
            sinVisita: c.sinVisita,
            pendientes: c.pendientes,
          ),
          if (_cargando) const LinearProgressIndicator(),
          if (_error != null) CajaError(_error!, alReintentar: _cargar),
          if (!_cargando && _error == null && _lista.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'No hay paradas programadas para esa fecha.',
                textAlign: TextAlign.center,
              ),
            ),
          CuadriculaTarjetas(
            espacio: 8,
            children: [for (final l in _lista) FilaLlegada(llegada: l)],
          ),
        ],
      ),
    );
  }
}
