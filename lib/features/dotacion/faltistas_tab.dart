// lib/features/dotacion/faltistas_tab.dart
// Pestaña "Faltistas" de RRHH: "No asistió" (confirmados, con motivo) y
// "Sin verificar" (nadie los revisó). En los sin verificar, "Registrar
// falta" abre la falta manual con el guardia y la fecha ya llenos.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../monitoreo/comunes.dart';
import '../rrhh/falta_manual_page.dart';
import 'dotacion_service.dart';
import 'dotacion_widgets.dart';

class FaltistasTab extends StatefulWidget {
  const FaltistasTab({super.key});

  @override
  State<FaltistasTab> createState() => _FaltistasTabState();
}

class _FaltistasTabState extends State<FaltistasTab>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const DotacionService();

  late final String _hoy = hoyHonduras();
  late String _fecha = _hoy;
  List<Faltista> _lista = [];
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
      final r = await _servicio.faltistasDelDia(_fecha);
      if (mounted) setState(() => _lista = r);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _registrarFalta(Faltista f) async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => FaltaManualPage(
          fechaInicial: _fecha,
          guardiaIdInicial: f.guardiaId,
          puestoIdInicial: f.puestoId,
        ),
      ),
    );
    if (ok == true && mounted) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final esquema = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          SelectorFechaDotacion(
            fecha: _fecha,
            hoy: _hoy,
            habilitado: !_cargando,
            alCambiar: (f) {
              setState(() => _fecha = f);
              _cargar();
            },
          ),
          const SizedBox(height: 8),
          Card(
            color: esquema.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: esquema.onSecondaryContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Sin verificar no genera descuento hasta que se '
                      'registre la falta',
                      style: TextStyle(color: esquema.onSecondaryContainer),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_cargando) const LinearProgressIndicator(),
          if (_error != null) CajaError(_error!, alReintentar: _cargar),
          if (!_cargando && _error == null)
            ListaFaltistas(
              faltistas: _lista,
              alRegistrarFalta: _registrarFalta,
            ),
        ],
      ),
    );
  }
}
