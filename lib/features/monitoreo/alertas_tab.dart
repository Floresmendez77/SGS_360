// lib/features/monitoreo/alertas_tab.dart
// Pestaña "Alertas": pendientes primero, luego las atendidas hoy.
// Filtro por tipo, "Atender" con confirmación, bajar para recargar y
// recarga automática cada 30 s mientras la pantalla está abierta.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/responsivo.dart';
import '../../core/tema.dart';
import '../reportes/reportes_jefes_tab.dart' show ReportesDelDiaPage;
import '../reportes_ausencia/reportes_ausencia_page.dart';
import 'comunes.dart';
import 'monitoreo_service.dart';

IconData iconoTipoAlerta(String tipo) => switch (tipo) {
  'guardia_ausente' => Icons.person_off,
  'presente_sin_carnet' => Icons.badge_outlined,
  'guardia_tarde' => Icons.schedule,
  'supervisor_tarde' => Icons.directions_run,
  'visita_corta' => Icons.timer_off_outlined,
  'salida_fuera_radio' => Icons.wrong_location_outlined,
  'sin_guardia_en_turno' => Icons.no_accounts,
  'novedad_grave' => Icons.warning_amber,
  'dotacion_baja' => Icons.group_remove,
  'ronda_incompleta' => Icons.share_location,
  'reporte_jefe' => Icons.campaign_outlined,
  'baja_automatica' => Icons.person_remove,
  'guardia_riesgo_baja' => Icons.report_problem_outlined,
  'reporte_ausencia' => Icons.medical_information_outlined,
  _ => Icons.notifications_outlined,
};

class AlertasTab extends StatefulWidget {
  /// Se actualiza con el número de alertas pendientes (para la pestaña).
  final ValueNotifier<int> pendientes;

  const AlertasTab({super.key, required this.pendientes});

  @override
  State<AlertasTab> createState() => _AlertasTabState();
}

class _AlertasTabState extends State<AlertasTab>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const MonitoreoService();

  List<Alerta> _alertas = [];
  List<String> _avisos = [];
  bool _cargando = true;
  String? _error;
  final _tipos = <String>{}; // filtro; vacío = todos
  String? _atendiendo; // id de la alerta en proceso
  Timer? _auto;

  @override
  bool get wantKeepAlive => true; // sigue viva (y recargando) en la otra pestaña

  @override
  void initState() {
    super.initState();
    _cargar();
    _auto = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && !_cargando && _atendiendo == null) _cargar();
    });
  }

  @override
  void dispose() {
    _auto?.cancel();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final r = await _servicio.alertas();
      if (!mounted) return;
      setState(() {
        _alertas = r.datos;
        _avisos = r.avisos;
      });
      widget.pendientes.value = r.datos.where((a) => !a.atendida).length;
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _atender(Alerta a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Atender alerta'),
        content: Text(
          '${nombreTipoAlerta(a.tipo)} — ${a.puesto}\n\n${a.mensaje}\n\n'
          '¿Marcar como atendida?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Atender'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _atendiendo = a.id);
    try {
      await _servicio.atenderAlerta(a.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Alerta atendida.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(mensajeDeError(e))));
    } finally {
      if (mounted) setState(() => _atendiendo = null);
    }
    if (mounted) await _cargar(); // refresca en ambos casos
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final visibles = filtrarPorTipo(_alertas, _tipos);
    final pendientes = visibles.where((a) => !a.atendida).toList();
    final atendidas = visibles.where((a) => a.atendida).toList();

    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          _filtros(context),
          if (_cargando) const LinearProgressIndicator(),
          if (_error != null) CajaError(_error!, alReintentar: _cargar),
          AvisosDatos(_avisos),
          if (!_cargando && _error == null && visibles.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                _tipos.isEmpty
                    ? 'No hay alertas pendientes ni atendidas hoy.'
                    : 'No hay alertas de los tipos elegidos.',
                textAlign: TextAlign.center,
              ),
            ),
          if (pendientes.isNotEmpty)
            _titulo(context, 'Pendientes (${pendientes.length})'),
          CuadriculaTarjetas(
            espacio: 8,
            children: [for (final a in pendientes) _tarjeta(context, a)],
          ),
          if (atendidas.isNotEmpty)
            _titulo(context, 'Atendidas hoy (${atendidas.length})'),
          CuadriculaTarjetas(
            espacio: 8,
            children: [for (final a in atendidas) _tarjeta(context, a)],
          ),
        ],
      ),
    );
  }

  Widget _filtros(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final t in tiposAlerta)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: FilterChip(
                avatar: Icon(iconoTipoAlerta(t), size: 18),
                label: Text(nombreTipoAlerta(t)),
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
          if (_tipos.isNotEmpty)
            TextButton(
              onPressed: () => setState(_tipos.clear),
              child: const Text('Quitar filtro'),
            ),
        ],
      ),
    );
  }

  Widget _titulo(BuildContext context, String texto) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
    child: Text(texto, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _tarjeta(BuildContext context, Alerta a) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final est = context.estados;
    final color = switch (tonoAlerta(a.tipo)) {
      TonoAlerta.rojo => est.alerta,
      TonoAlerta.naranja => est.tarde,
      TonoAlerta.azul => esquema.primary,
    };
    final descripcion = descripcionTipoAlerta(a.tipo);
    final alTocar = switch (a.tipo) {
      'reporte_jefe' => () => _abrirReportes(a),
      'reporte_ausencia' => _abrirReportesAusencia,
      _ => null,
    };
    final atendiendo = _atendiendo == a.id;
    return Opacity(
      opacity: a.atendida ? 0.6 : 1,
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: a.atendida
              ? BorderSide.none
              : BorderSide(color: color, width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: alTocar,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: color.withValues(alpha: 0.12),
                  foregroundColor: color,
                  child: Icon(iconoTipoAlerta(a.tipo)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              nombreTipoAlerta(a.tipo),
                              style: tema.textTheme.labelLarge?.copyWith(
                                color: color,
                              ),
                            ),
                          ),
                          Text(momentoHonduras(a.creadoEn)),
                        ],
                      ),
                      if (descripcion.isNotEmpty)
                        Text(
                          descripcion,
                          style: tema.textTheme.bodySmall?.copyWith(
                            color: color,
                          ),
                        ),
                      const SizedBox(height: 2),
                      Text(a.mensaje, style: tema.textTheme.bodyLarge),
                      const SizedBox(height: 4),
                      Text('Puesto: ${a.puesto}'),
                      Text(
                        esAlertaDeJefe(a.tipo)
                            ? 'Jefe regional: ${a.supervisor}'
                            : 'Supervisor: ${a.supervisor}',
                      ),
                      if (alTocar != null)
                        Text(
                          a.tipo == 'reporte_ausencia'
                              ? 'Toca para ver los reportes de ausencia.'
                              : 'Toca para ver los reportes de ese día.',
                          style: tema.textTheme.bodySmall?.copyWith(
                            color: esquema.primary,
                          ),
                        ),
                      if (a.atendida)
                        Text(
                          a.atendidaEn == null
                              ? 'Atendida'
                              : 'Atendida a las ${momentoHonduras(a.atendidaEn!)}',
                          style: TextStyle(color: esquema.primary),
                        )
                      else
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.tonal(
                            onPressed: _atendiendo != null
                                ? null
                                : () => _atender(a),
                            child: atendiendo
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('Atender'),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _abrirReportesAusencia() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => const ReportesAusenciaPage(
          titulo: 'Reportes de ausencia',
          estadoInicial: 'pendiente',
        ),
      ),
    );
  }

  void _abrirReportes(Alerta a) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ReportesDelDiaPage(fecha: hoyHonduras(a.creadoEn)),
      ),
    );
  }
}
