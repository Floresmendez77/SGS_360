// lib/features/rrhh/asistencias_tab.dart
// Pestaña "Asistencias": rango de fechas (por defecto, últimos 7 días),
// búsqueda por nombre de guardia, detalle con correcciones y el botón
// "Registrar falta manual". En pantalla grande, tabla (Paso 17).
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/responsivo.dart';
import '../../core/tabla.dart';
import '../../core/tema.dart';
import '../monitoreo/comunes.dart';
import 'detalle_asistencia_page.dart';
import 'falta_manual_page.dart';
import 'rrhh_service.dart';

class AsistenciasTab extends StatefulWidget {
  const AsistenciasTab({super.key});

  @override
  State<AsistenciasTab> createState() => _AsistenciasTabState();
}

class _AsistenciasTabState extends State<AsistenciasTab>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const RrhhService();
  final _busqueda = TextEditingController();

  late final String _hoy = hoyHonduras();
  late String _desde = sumarDias(_hoy, -6); // 7 días contando hoy
  late String _hasta = _hoy;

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
      final r = await _servicio.asistencias(desde: _desde, hasta: _hasta);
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

  Future<void> _elegirRango() async {
    final hoy = DateTime.parse(_hoy);
    final rango = await showDateRangePicker(
      context: context,
      firstDate: hoy.subtract(const Duration(days: 365)),
      lastDate: hoy,
      initialDateRange: DateTimeRange(
        start: DateTime.parse(_desde),
        end: DateTime.parse(_hasta),
      ),
      helpText: 'Rango de fechas',
    );
    if (rango == null || !mounted) return;
    setState(() {
      _desde = textoDeFecha(rango.start);
      _hasta = textoDeFecha(rango.end);
    });
    await _cargar();
  }

  Future<void> _abrir(AsistenciaRrhh a) async {
    final cambio = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => DetalleAsistenciaPage(asistencia: a)),
    );
    if (cambio == true && mounted) await _cargar();
  }

  Future<void> _faltaManual() async {
    final ok = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => const FaltaManualPage()));
    if (ok == true && mounted) await _cargar();
  }

  (Color, Color) _colores(BuildContext context, String estado) {
    final est = context.estados;
    return switch (estado) {
      'asistio' => (est.okFondo, est.okTexto),
      'tardo' => (est.tardeFondo, est.tardeTexto),
      'no_asistio' => (est.alertaFondo, est.alertaTexto),
      _ => (est.neutroFondo, est.neutroTexto),
    };
  }

  Widget _tabla(BuildContext context) => VistaTabla(
    arriba: [
      if (_cargando) const LinearProgressIndicator(),
      if (_error != null) CajaError(_error!, alReintentar: _cargar),
      AvisosDatos(_avisos),
    ],
    tabla: TablaDatos<AsistenciaRrhh>(
      filas: _lista,
      textoBuscar: 'Buscar guardia o puesto',
      ordenInicial: 0,
      ascendenteInicial: false,
      vacio: 'No hay asistencias en ese rango.',
      alTocar: _abrir,
      acciones: [
        OutlinedButton.icon(
          onPressed: _elegirRango,
          icon: const Icon(Icons.date_range),
          label: Text('${fechaCorta(_desde)} – ${fechaCorta(_hasta)}'),
        ),
        FilledButton.tonalIcon(
          onPressed: _faltaManual,
          icon: const Icon(Icons.person_off),
          label: const Text('Falta manual'),
        ),
      ],
      columnas: [
        ColumnaTabla(
          titulo: 'Fecha',
          texto: (a) => fechaCorta(a.fecha),
          valor: (a) => a.fecha,
        ),
        ColumnaTabla(
          titulo: 'Guardia',
          ancho: 200,
          flex: 4,
          texto: (a) => a.guardia,
        ),
        ColumnaTabla(
          titulo: 'Puesto',
          ancho: 180,
          flex: 3,
          filtrable: true,
          texto: (a) => a.puesto,
        ),
        ColumnaTabla(
          titulo: 'Estado',
          ancho: 140,
          filtrable: true,
          texto: (a) => a.estadoTexto,
          celda: (ctx, a) {
            final (fondo, color) = _colores(ctx, a.estado);
            return EtiquetaTabla(a.estadoTexto, fondo: fondo, color: color);
          },
        ),
        ColumnaTabla(
          titulo: 'Observaciones',
          ancho: 200,
          flex: 3,
          ordenable: false,
          texto: (a) => [
            if (a.sinCarnet) 'Sin carnet',
            if (a.salidaAnticipada) 'Salida antes',
            if (a.esTardanza) a.resultadoTardanza,
          ].join(' · '),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (context.usaTablas) return _tabla(context);
    final visibles = _lista
        .where((a) => coincideNombre(a.guardia, _busqueda.text))
        .toList();
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _elegirRango,
                  icon: const Icon(Icons.date_range),
                  label: Text('${fechaCorta(_desde)} – ${fechaCorta(_hasta)}'),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: _faltaManual,
                icon: const Icon(Icons.person_off),
                label: const Text('Falta manual'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _busqueda,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Buscar por nombre de guardia',
              border: const OutlineInputBorder(),
              isDense: true,
              suffixIcon: _busqueda.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(_busqueda.clear),
                    ),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          if (_cargando) const LinearProgressIndicator(),
          if (_error != null) CajaError(_error!, alReintentar: _cargar),
          AvisosDatos(_avisos),
          if (!_cargando && _error == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
              child: Text(
                visibles.isEmpty
                    ? 'No hay asistencias en ese rango'
                          '${_busqueda.text.isEmpty ? '' : ' con ese nombre'}.'
                    : '${visibles.length} asistencia(s)',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          for (final a in visibles) _tarjeta(context, a),
        ],
      ),
    );
  }

  Widget _tarjeta(BuildContext context, AsistenciaRrhh a) {
    final est = context.estados;
    final (Color fondo, Color texto) = switch (a.estado) {
      'asistio' => (est.okFondo, est.okTexto),
      'tardo' => (est.tardeFondo, est.tardeTexto),
      'no_asistio' => (est.alertaFondo, est.alertaTexto),
      _ => (est.neutroFondo, est.neutroTexto),
    };
    Widget marca(String t, IconData icono) => Padding(
      padding: const EdgeInsets.only(right: 6, top: 4),
      child: Chip(
        avatar: Icon(icono, size: 16),
        label: Text(t),
        visualDensity: VisualDensity.compact,
        side: BorderSide.none,
      ),
    );
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _abrir(a),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      a.guardia,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  Chip(
                    label: Text(a.estadoTexto, style: TextStyle(color: texto)),
                    backgroundColor: fondo,
                    side: BorderSide.none,
                  ),
                ],
              ),
              Text('${a.puesto} · ${fechaCorta(a.fecha)}'),
              Wrap(
                children: [
                  if (a.sinCarnet) marca('Sin carnet', Icons.badge_outlined),
                  if (a.salidaAnticipada)
                    marca('Salida antes', Icons.directions_walk),
                  if (a.esTardanza)
                    marca(a.resultadoTardanza, Icons.balance_outlined),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
