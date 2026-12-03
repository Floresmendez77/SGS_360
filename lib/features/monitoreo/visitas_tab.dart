// lib/features/monitoreo/visitas_tab.dart
// Pestaña "Visitas de hoy" (día de Honduras): en curso arriba con minutos en
// vivo, luego completas e incompletas (con el motivo derivado).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/responsivo.dart';
import '../../core/tema.dart';
import 'comunes.dart';
import 'monitoreo_service.dart';

class VisitasTab extends StatefulWidget {
  /// Qué hacer al tocar una visita (abrir el detalle).
  final void Function(VisitaMonitoreo visita)? alTocar;

  const VisitasTab({super.key, this.alTocar});

  @override
  State<VisitasTab> createState() => _VisitasTabState();
}

class _VisitasTabState extends State<VisitasTab>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const MonitoreoService();

  List<VisitaMonitoreo> _visitas = [];
  List<String> _avisos = [];
  bool _cargando = true;
  String? _error;
  Timer? _reloj;
  int _ticks = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _cargar();
    // Cada 15 s redibuja (minutos en vivo); cada 30 s recarga del servidor.
    _reloj = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!mounted) return;
      _ticks++;
      if (_ticks.isEven && !_cargando) {
        _cargar();
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final r = await _servicio.visitasDeHoy();
      if (!mounted) return;
      setState(() {
        _visitas = r.datos;
        _avisos = r.avisos;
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
    final enCurso = _visitas.where((v) => v.enCurso).length;
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          if (_cargando) const LinearProgressIndicator(),
          if (_error != null) CajaError(_error!, alReintentar: _cargar),
          AvisosDatos(_avisos),
          if (!_cargando && _error == null && _visitas.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No hay visitas registradas hoy.',
                textAlign: TextAlign.center,
              ),
            ),
          if (_visitas.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
              child: Text(
                '${_visitas.length} visita(s) hoy · $enCurso en curso',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          CuadriculaTarjetas(
            espacio: 8,
            children: [for (final v in _visitas) _tarjeta(context, v)],
          ),
        ],
      ),
    );
  }

  Widget _tarjeta(BuildContext context, VisitaMonitoreo v) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final est = context.estados;
    final (Color fondo, Color texto) = switch (v.estado) {
      'en_curso' => (esquema.primaryContainer, esquema.onPrimaryContainer),
      'completa' => (est.okFondo, est.okTexto),
      'incompleta' => (est.alertaFondo, est.alertaTexto),
      _ => (esquema.surfaceContainerHighest, esquema.onSurfaceVariant),
    };
    final motivos = v.incompleta ? v.motivosIncompleta : const <String>[];
    final salida = v.salidaEn == null ? '—' : horaHonduras(v.salidaEn!);

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: v.incompleta
            ? BorderSide(color: esquema.error, width: 1.5)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: widget.alTocar == null ? null : () => widget.alTocar!(v),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(v.puesto, style: tema.textTheme.titleMedium),
                  ),
                  Chip(
                    label: Text(v.estadoTexto, style: TextStyle(color: texto)),
                    backgroundColor: fondo,
                    side: BorderSide.none,
                  ),
                ],
              ),
              Text('Supervisor: ${v.supervisor}'),
              const SizedBox(height: 4),
              Text(
                'Llegada ${horaHonduras(v.llegadaEn)} · Salida $salida · '
                '${v.minutos()} min${v.enCurso ? ' (en vivo)' : ''}',
              ),
              if (v.incompleta) ...[
                const SizedBox(height: 6),
                if (motivos.isEmpty)
                  Text(
                    'Incompleta (sin motivo derivable con los datos guardados)',
                    style: TextStyle(color: esquema.error),
                  ),
                for (final m in motivos)
                  Row(
                    children: [
                      Icon(Icons.cancel, size: 16, color: esquema.error),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(m, style: TextStyle(color: esquema.error)),
                      ),
                    ],
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
