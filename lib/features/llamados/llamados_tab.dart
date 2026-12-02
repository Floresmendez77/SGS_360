// lib/features/llamados/llamados_tab.dart
// Pestaña "Llamados" (Gerencia, solo lectura): llamados de los últimos 180
// días con buscador por nombre. Al tocar uno se abre el historial del
// guardia con su resumen.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../monitoreo/comunes.dart';
import '../rrhh/rrhh_service.dart' show coincideNombre;
import 'llamados_service.dart';
import 'llamados_widgets.dart';

class LlamadosTab extends StatefulWidget {
  const LlamadosTab({super.key});

  @override
  State<LlamadosTab> createState() => _LlamadosTabState();
}

class _LlamadosTabState extends State<LlamadosTab>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const LlamadosService();
  final _busqueda = TextEditingController();
  List<LlamadoConGuardia> _lista = [];
  List<String> _avisos = [];
  bool _cargando = true;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final r = await _servicio.recientes();
      if (!mounted) return;
      setState(() {
        _lista = r.datos;
        _avisos = r.avisos;
      });
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _abrir(LlamadoConGuardia l) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(l.guardia)),
          body: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              LlamadosGuardiaSeccion(
                guardiaId: l.llamado.guardiaId,
                guardiaNombre: l.guardia,
                puedeRegistrar: false,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final visibles = _lista
        .where((l) => coincideNombre(l.guardia, _busqueda.text))
        .toList();
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          TextField(
            controller: _busqueda,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Buscar por nombre de guardia',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          if (_cargando) const LinearProgressIndicator(),
          if (_error != null) CajaError(_error!, alReintentar: _cargar),
          AvisosDatos(_avisos),
          if (!_cargando && _error == null)
            Padding(
              padding: const EdgeInsets.all(4),
              child: Text(
                visibles.isEmpty
                    ? 'No hay llamados en los últimos $diasVentanaLlamados días.'
                    : '${visibles.length} llamado(s) en los últimos '
                          '$diasVentanaLlamados días',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          for (final l in visibles)
            FilaLlamado(
              llamado: l.llamado,
              guardia: l.guardia,
              alTocar: () => _abrir(l),
            ),
        ],
      ),
    );
  }
}
