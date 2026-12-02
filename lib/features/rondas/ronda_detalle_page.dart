// lib/features/rondas/ronda_detalle_page.dart
// Detalle de una parada de ronda: datos del día y progreso por punto
// (ronda_progreso; nunca muestra códigos QR). Solo lectura.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/tema.dart';
import '../monitoreo/comunes.dart';
import 'rondas_service.dart';
import 'rondas_widgets.dart';

class RondaDetallePage extends StatefulWidget {
  final ParadaRonda ronda;

  const RondaDetallePage({super.key, required this.ronda});

  @override
  State<RondaDetallePage> createState() => _RondaDetallePageState();
}

class _RondaDetallePageState extends State<RondaDetallePage> {
  final _servicio = const RondasService();
  List<PuntoProgreso> _puntos = [];
  bool _cargando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.ronda.rondaId != null) _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final p = await _servicio.progreso(widget.ronda.rondaId!);
      if (mounted) setState(() => _puntos = p);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.ronda;
    final tema = Theme.of(context);
    final est = context.estados;
    final ini = r.iniciadaEn, fin = r.terminadaEn;
    return Scaffold(
      appBar: AppBar(title: Text(r.puestoNombre)),
      body: RefreshIndicator(
        onRefresh: () async {
          if (r.rondaId != null) await _cargar();
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            r.jefeNombre,
                            style: tema.textTheme.titleMedium,
                          ),
                        ),
                        ChipRonda(situacion: r.situacion),
                      ],
                    ),
                    Text('${fechaCorta(r.fecha)} · Parada ${r.orden}'),
                    Text('Hora esperada: ${r.horaEsperada ?? 'sin hora'}'),
                    Text(r.textoPuntosRonda),
                    Text(r.textoMinutos),
                    if (ini != null) Text('Inició: ${momentoHonduras(ini)}'),
                    if (fin != null) Text('Terminó: ${momentoHonduras(fin)}'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (r.rondaId == null)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Esta parada todavía no tiene una ronda iniciada.',
                  textAlign: TextAlign.center,
                ),
              ),
            if (_cargando) const LinearProgressIndicator(),
            if (_error != null) CajaError(_error!, alReintentar: _cargar),
            if (r.rondaId != null &&
                !_cargando &&
                _error == null &&
                _puntos.isEmpty)
              const Text('El servidor no devolvió puntos para esta ronda.'),
            for (final p in _puntos)
              Card(
                child: ListTile(
                  leading: p.escaneado
                      ? Icon(Icons.check_circle, color: est.ok)
                      : Icon(Icons.radio_button_unchecked, color: est.neutro),
                  title: Text(p.nombre),
                  subtitle: Text(
                    p.escaneado
                        ? (p.escaneadoEn == null
                              ? 'Escaneado'
                              : 'Escaneado a las ${momentoHonduras(p.escaneadoEn!)}')
                        : 'Sin escanear',
                  ),
                  trailing: Text('#${p.orden}'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
