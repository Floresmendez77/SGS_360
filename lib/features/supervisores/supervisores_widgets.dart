// lib/features/supervisores/supervisores_widgets.dart
// Piezas compartidas: chip de situación, contadores del día, fila de una
// parada y la página con las paradas de un rango (opcionalmente de un solo
// supervisor).
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/tema.dart';
import '../monitoreo/comunes.dart';
import 'supervisores_service.dart';

/// Colores del tema para cada tono: (fondo, texto).
(Color, Color) coloresTono(BuildContext context, TonoSituacion tono) {
  final est = context.estados;
  return switch (tono) {
    TonoSituacion.verde => (est.okFondo, est.okTexto),
    TonoSituacion.naranja => (est.tardeFondo, est.tardeTexto),
    TonoSituacion.rojo => (est.alertaFondo, est.alertaTexto),
    TonoSituacion.gris => (est.neutroFondo, est.neutroTexto),
  };
}

class ChipSituacion extends StatelessWidget {
  final String texto;
  final TonoSituacion tono;

  const ChipSituacion({super.key, required this.texto, required this.tono});

  @override
  Widget build(BuildContext context) {
    final (fondo, color) = coloresTono(context, tono);
    return Chip(
      label: Text(texto, style: TextStyle(color: color)),
      backgroundColor: fondo,
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
    );
  }
}

/// Contadores: a tiempo, tarde, sin visita y (opcional) pendientes.
class ContadoresSituacion extends StatelessWidget {
  final int aTiempo;
  final int tarde;
  final int sinVisita;
  final int? pendientes;

  const ContadoresSituacion({
    super.key,
    required this.aTiempo,
    required this.tarde,
    required this.sinVisita,
    this.pendientes,
  });

  @override
  Widget build(BuildContext context) {
    Widget caja(int n, String texto, TonoSituacion tono) {
      final (fondo, color) = coloresTono(context, tono);
      return Expanded(
        child: Card(
          color: fondo,
          margin: const EdgeInsets.all(3),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Column(
              children: [
                Text(
                  '$n',
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(color: color),
                ),
                Text(
                  texto,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: color, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        caja(aTiempo, 'A tiempo', TonoSituacion.verde),
        caja(tarde, 'Tarde', TonoSituacion.naranja),
        caja(sinVisita, 'Sin visita', TonoSituacion.rojo),
        if (pendientes != null)
          caja(pendientes!, 'Pendientes', TonoSituacion.gris),
      ],
    );
  }
}

/// Una parada: supervisor (o fecha), puesto, hora esperada, llegada y chip.
class FilaLlegada extends StatelessWidget {
  final LlegadaSupervisor llegada;

  /// true: el título es la fecha (detalle de un supervisor).
  final bool tituloFecha;

  const FilaLlegada({
    super.key,
    required this.llegada,
    this.tituloFecha = false,
  });

  @override
  Widget build(BuildContext context) {
    final l = llegada;
    final chip = l.chip;
    final tema = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tituloFecha ? fechaCorta(l.fecha) : l.supervisorNombre,
                    style: tema.textTheme.titleMedium,
                  ),
                  Text(l.puestoNombre),
                  Text(
                    'Esperada: ${l.horaEsperada ?? 'sin hora'} · '
                    'Llegó: ${l.horaLlegada ?? '—'}',
                    style: tema.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            ChipSituacion(texto: chip.texto, tono: chip.tono),
          ],
        ),
      ),
    );
  }
}

/// Paradas de un rango. Si `supervisorId` no es nulo, solo las de ese
/// supervisor. Solo lectura.
class LlegadasPage extends StatefulWidget {
  final String titulo;
  final String desde;
  final String hasta;
  final String? supervisorId;
  final Widget? encabezado;

  const LlegadasPage({
    super.key,
    required this.titulo,
    required this.desde,
    required this.hasta,
    this.supervisorId,
    this.encabezado,
  });

  @override
  State<LlegadasPage> createState() => _LlegadasPageState();
}

class _LlegadasPageState extends State<LlegadasPage> {
  final _servicio = const SupervisoresService();
  List<LlegadaSupervisor> _lista = [];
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
      final todas = await _servicio.llegadas(
        desde: widget.desde,
        hasta: widget.hasta,
      );
      if (!mounted) return;
      setState(
        () => _lista = widget.supervisorId == null
            ? todas
            : todas
                  .where((l) => l.supervisorId == widget.supervisorId)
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
    final c = contarSituaciones(_lista);
    final unDia = widget.desde == widget.hasta;
    return Scaffold(
      appBar: AppBar(title: Text(widget.titulo)),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
          children: [
            Text(
              unDia
                  ? fechaCorta(widget.desde)
                  : '${fechaCorta(widget.desde)} – ${fechaCorta(widget.hasta)}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            ?widget.encabezado,
            const SizedBox(height: 8),
            ContadoresSituacion(
              aTiempo: c.aTiempo,
              tarde: c.tarde,
              sinVisita: c.sinVisita,
              pendientes: c.pendientes,
            ),
            if (_cargando) const LinearProgressIndicator(),
            if (_error != null) CajaError(_error!, alReintentar: _cargar),
            if (!_cargando && _error == null && _lista.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('No hay paradas programadas en ese rango.'),
              ),
            for (final l in _lista)
              FilaLlegada(llegada: l, tituloFecha: widget.supervisorId != null),
          ],
        ),
      ),
    );
  }
}
