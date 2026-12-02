// lib/features/dotacion/resumen_dotacion_card.dart
// Tarjeta de Gerencia: puestos con dotación completa / incompleta de hoy.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/tema.dart';
import 'dotacion_service.dart';

class ResumenDotacionCard extends StatefulWidget {
  const ResumenDotacionCard({super.key});

  @override
  State<ResumenDotacionCard> createState() => _ResumenDotacionCardState();
}

class _ResumenDotacionCardState extends State<ResumenDotacionCard> {
  final _servicio = const DotacionService();
  late final String _hoy = hoyHonduras();
  ({int completas, int incompletas})? _resumen;
  int _justificados = 0;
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
      final puestos = await _servicio.dotacionDelDia(_hoy);
      if (mounted) {
        setState(() {
          _resumen = resumenDotacion(puestos);
          _justificados = totalJustificados(puestos);
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final est = context.estados;
    final r = _resumen;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Dotación de hoy · ${fechaCorta(_hoy)}',
                    style: tema.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Actualizar',
                  onPressed: _cargando ? null : _cargar,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            if (_cargando) const LinearProgressIndicator(),
            if (_error != null)
              Text(_error!, style: TextStyle(color: tema.colorScheme.error)),
            if (r != null && _error == null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  _numero(
                    context,
                    r.completas,
                    'con dotación completa',
                    est.ok,
                  ),
                  Text(' / ', style: tema.textTheme.headlineMedium),
                  _numero(
                    context,
                    r.incompletas,
                    'con dotación incompleta',
                    est.alerta,
                  ),
                ],
              ),
              if (_justificados > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    textoJustificados(_justificados),
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _numero(BuildContext context, int n, String texto, Color color) {
    final tema = Theme.of(context);
    return Expanded(
      child: Column(
        children: [
          Text(
            '$n',
            style: tema.textTheme.displaySmall?.copyWith(color: color),
          ),
          Text('puestos $texto', textAlign: TextAlign.center),
        ],
      ),
    );
  }
}
