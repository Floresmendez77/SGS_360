// lib/features/admin/puesto_detalle_page.dart
// Detalle de un puesto: datos, "Editar", "Ver QR", "Puntos de control"
// (pantalla del Paso 12 con este puesto) y "Desactivar" / "Activar".
// Cierra devolviendo true si algo cambió (para recargar la lista).
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/tema.dart';
import '../guardias/guardias_service.dart' show Puesto;
import '../monitoreo/comunes.dart';
import '../rondas/puntos_control_page.dart';
import 'admin_service.dart';
import 'puesto_form_page.dart';
import 'puesto_qr_page.dart';

class PuestoDetallePage extends StatefulWidget {
  final PuestoAdmin puesto;

  const PuestoDetallePage({super.key, required this.puesto});

  @override
  State<PuestoDetallePage> createState() => _PuestoDetallePageState();
}

class _PuestoDetallePageState extends State<PuestoDetallePage> {
  final _servicio = const AdminService();
  late PuestoAdmin _p = widget.puesto;
  bool _cambio = false;
  bool _ocupado = false;
  String? _error;

  Future<void> _recargar() async {
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      final l = await _servicio.puestos();
      final p = l.where((x) => x.puestoId == _p.puestoId);
      if (mounted && p.isNotEmpty) setState(() => _p = p.first);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _editar() async {
    final ok = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => PuestoFormPage(puesto: _p)));
    if (ok != true || !mounted) return;
    _cambio = true;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Puesto guardado.')));
    await _recargar();
  }

  Future<void> _puntos() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            PuntosControlPage(puestoInicial: Puesto(_p.puestoId, _p.nombre)),
      ),
    );
    if (!mounted) return;
    _cambio = true;
    await _recargar();
  }

  Future<void> _cambiarEstado() async {
    final activar = !_p.activo;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(activar ? 'Activar puesto' : 'Desactivar puesto'),
        content: Text(
          activar
              ? '¿Activar ${_p.nombre}? Volverá a aparecer en las listas.'
              : '¿Desactivar ${_p.nombre}?\n\nNo se puede desactivar un '
                    'puesto con guardias asignados ni con una visita o ronda '
                    'en curso.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(activar ? 'Activar' : 'Desactivar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      await _servicio.cambiarEstado(_p.puestoId, activo: activar);
      _cambio = true;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(activar ? 'Puesto activado.' : 'Puesto desactivado.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
    if (mounted) await _recargar();
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final est = context.estados;
    final p = _p;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_cambio);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(p.nombre)),
        body: RefreshIndicator(
          onRefresh: _recargar,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_ocupado) const LinearProgressIndicator(),
              if (_error != null) CajaError(_error!),
              Row(
                children: [
                  Expanded(
                    child: Text(p.nombre, style: tema.textTheme.headlineSmall),
                  ),
                  if (!p.activo)
                    Chip(
                      label: Text(
                        'Inactivo',
                        style: TextStyle(color: est.neutroTexto),
                      ),
                      backgroundColor: est.neutroFondo,
                      side: BorderSide.none,
                    ),
                ],
              ),
              Text(p.regionNombre),
              const SizedBox(height: 8),
              _dato(Icons.radar, 'Radio', '${p.radioMetros} m'),
              _dato(
                Icons.timer_outlined,
                'Tiempo mínimo de visita',
                '${p.tiempoMinimoMinutos} min',
              ),
              _dato(
                Icons.groups_outlined,
                'Dotación requerida',
                '${p.dotacionRequerida}',
              ),
              _dato(
                Icons.badge_outlined,
                'Guardias asignados',
                '${p.guardiasAsignados}',
              ),
              _dato(Icons.qr_code_2, 'Puntos de control', '${p.puntosControl}'),
              _dato(Icons.route, 'Minutos de ronda', '${p.rondaMinutos} min'),
              _dato(
                Icons.place_outlined,
                'Ubicación',
                p.latitud == null || p.longitud == null
                    ? 'Sin ubicación'
                    : '${p.latitud!.toStringAsFixed(5)}, '
                          '${p.longitud!.toStringAsFixed(5)}',
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _ocupado ? null : _editar,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Editar'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _ocupado
                    ? null
                    : () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => PuestoQrPage(
                            puestoId: p.puestoId,
                            puestoNombre: p.nombre,
                          ),
                        ),
                      ),
                icon: const Icon(Icons.qr_code),
                label: const Text('Ver QR'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _ocupado ? null : _puntos,
                icon: const Icon(Icons.share_location),
                label: const Text('Puntos de control'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: p.activo ? est.alerta : est.ok,
                ),
                onPressed: _ocupado ? null : _cambiarEstado,
                icon: Icon(p.activo ? Icons.block : Icons.check_circle_outline),
                label: Text(p.activo ? 'Desactivar' : 'Activar'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dato(IconData icono, String etiqueta, String valor) => ListTile(
    contentPadding: EdgeInsets.zero,
    dense: true,
    leading: Icon(icono),
    title: Text(etiqueta),
    trailing: Text(valor, style: Theme.of(context).textTheme.titleSmall),
  );
}
