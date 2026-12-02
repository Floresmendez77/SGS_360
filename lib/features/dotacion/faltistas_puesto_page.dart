// lib/features/dotacion/faltistas_puesto_page.dart
// Faltistas de un puesto en una fecha (se abre desde la pestaña Dotación).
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
  bool _cargando = true;
  String? _error;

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
      final todos = await _servicio.faltistasDelDia(widget.fecha);
      if (!mounted) return;
      setState(
        () => _lista = todos
            .where((f) => f.puestoId == widget.puesto.puestoId)
            .toList(),
      );
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.puesto;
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
              subtitle: Text(fechaCorta(widget.fecha)),
            ),
            if (_cargando) const LinearProgressIndicator(),
            if (_error != null) CajaError(_error!, alReintentar: _cargar),
            if (!_cargando && _error == null)
              ListaFaltistas(faltistas: _lista, mostrarPuesto: false),
          ],
        ),
      ),
    );
  }
}
