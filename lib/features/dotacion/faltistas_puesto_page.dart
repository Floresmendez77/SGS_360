// lib/features/dotacion/faltistas_puesto_page.dart
// Detalle de un puesto en una fecha (se abre desde la pestaña Dotación):
// "Cupos de hoy" (cupos_del_dia, ordenados por cupo) y sus faltistas.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../monitoreo/comunes.dart';
import 'dotacion_service.dart';
import 'dotacion_widgets.dart';

class FaltistasPuestoPage extends StatefulWidget {
  final DotacionPuesto puesto;
  final String fecha;

  const FaltistasPuestoPage({
    super.key,
    required this.puesto,
    required this.fecha,
  });

  @override
  State<FaltistasPuestoPage> createState() => _FaltistasPuestoPageState();
}

class _FaltistasPuestoPageState extends State<FaltistasPuestoPage> {
  final _servicio = const DotacionService();
  List<Faltista> _lista = [];
  List<CupoDelDia> _cupos = [];
  bool _cargando = true;
  String? _error;
  String? _errorCupos;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
      _errorCupos = null;
    });
    await Future.wait([_cargarFaltistas(), _cargarCupos()]);
    if (mounted) setState(() => _cargando = false);
  }

  Future<void> _cargarFaltistas() async {
    try {
      final todos = await _servicio.faltistasDelDia(widget.fecha);
      if (!mounted) return;
      setState(
        () => _lista = todos
            .where((f) => f.puestoId == widget.puesto.puestoId)
            .toList(),
      );
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    }
  }

  Future<void> _cargarCupos() async {
    try {
      final c = await _servicio.cuposDelDia(
        widget.fecha,
        puestoId: widget.puesto.puestoId,
      );
      if (mounted) setState(() => _cupos = c);
    } catch (e) {
      if (mounted) setState(() => _errorCupos = mensajeDeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.puesto;
    final tema = Theme.of(context);
    final esHoy = widget.fecha == hoyHonduras();
    return Scaffold(
      appBar: AppBar(title: Text(p.puestoNombre)),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.groups_outlined),
              title: Text(
                'Presentes ${textoXdeY(p.presentes, p.dotacionRequerida)} '
                'requeridos',
              ),
              subtitle: Text(
                p.justificados > 0
                    ? '${fechaCorta(widget.fecha)} · '
                          '${textoJustificados(p.justificados)}'
                    : fechaCorta(widget.fecha),
              ),
            ),
            if (_cargando) const LinearProgressIndicator(),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
              child: Text(
                esHoy
                    ? 'Cupos de hoy (${_cupos.length})'
                    : 'Cupos del ${fechaCorta(widget.fecha)} (${_cupos.length})',
                style: tema.textTheme.titleMedium,
              ),
            ),
            if (_errorCupos != null)
              CajaError(_errorCupos!, alReintentar: _cargar),
            if (!_cargando && _errorCupos == null && _cupos.isEmpty)
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text('Nadie tiene cupo asignado en esta fecha.'),
              ),
            for (final c in _cupos)
              Card(
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.confirmation_number_outlined),
                  title: Text(c.texto),
                ),
              ),
            if (_error != null) CajaError(_error!, alReintentar: _cargar),
            if (!_cargando && _error == null)
              ListaFaltistas(faltistas: _lista, mostrarPuesto: false),
          ],
        ),
      ),
    );
  }
}
