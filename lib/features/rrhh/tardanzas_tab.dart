// lib/features/rrhh/tardanzas_tab.dart
// Pestaña "Tardanzas": pendientes de resolver primero, luego las resueltas
// de los últimos 15 días con su resultado.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../monitoreo/comunes.dart';
import '../monitoreo/detalle_visita_page.dart' show MiniaturaEvidencia;
import 'hoja_tardanza.dart';
import 'rrhh_service.dart';

class TardanzasTab extends StatefulWidget {
  /// Se actualiza con el número de tardanzas pendientes (para la pestaña).
  final ValueNotifier<int> pendientes;

  const TardanzasTab({super.key, required this.pendientes});

  @override
  State<TardanzasTab> createState() => _TardanzasTabState();
}

class _TardanzasTabState extends State<TardanzasTab>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const RrhhService();

  List<AsistenciaRrhh> _lista = [];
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

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final r = await _servicio.tardanzas();
      if (!mounted) return;
      setState(() {
        _lista = r.datos;
        _avisos = r.avisos;
      });
      widget.pendientes.value = r.datos
          .where((a) => a.tardanzaPendiente)
          .length;
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _abrir(AsistenciaRrhh a) async {
    final resultado = await abrirHojaTardanza(context, a);
    if (resultado == null || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(resultado)));
    await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final pendientes = _lista.where((a) => a.tardanzaPendiente).toList();
    final resueltas = _lista.where((a) => !a.tardanzaPendiente).toList();
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          if (_cargando) const LinearProgressIndicator(),
          if (_error != null) CajaError(_error!, alReintentar: _cargar),
          AvisosDatos(_avisos),
          if (!_cargando && _error == null && _lista.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No hay tardanzas pendientes ni resueltas en los últimos '
                '$diasResueltasVisibles días.',
                textAlign: TextAlign.center,
              ),
            ),
          if (pendientes.isNotEmpty)
            _titulo(context, 'Pendientes de resolver (${pendientes.length})'),
          for (final a in pendientes) _tarjeta(context, a),
          if (resueltas.isNotEmpty)
            _titulo(
              context,
              'Resueltas, últimos $diasResueltasVisibles días '
              '(${resueltas.length})',
            ),
          for (final a in resueltas) _tarjeta(context, a),
        ],
      ),
    );
  }

  Widget _titulo(BuildContext context, String texto) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
    child: Text(texto, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _tarjeta(BuildContext context, AsistenciaRrhh a) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final (Color fondo, Color texto) = switch (a.tardanzaCompensada) {
      null => (Colors.orange.shade100, Colors.orange.shade900),
      true => (esquema.primaryContainer, esquema.onPrimaryContainer),
      false => (esquema.errorContainer, esquema.onErrorContainer),
    };
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _abrir(a),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              if (a.fotoRuta != null)
                MiniaturaEvidencia(ruta: a.fotoRuta!, titulo: a.guardia)
              else
                const SizedBox(
                  width: 64,
                  height: 64,
                  child: Icon(Icons.no_photography_outlined),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.guardia, style: tema.textTheme.titleMedium),
                    Text(a.puesto),
                    Text(
                      '${fechaCorta(a.fecha)} · ${a.minutosTarde} min tarde',
                    ),
                  ],
                ),
              ),
              Chip(
                label: Text(
                  a.resultadoTardanza,
                  style: TextStyle(color: texto),
                ),
                backgroundColor: fondo,
                side: BorderSide.none,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
