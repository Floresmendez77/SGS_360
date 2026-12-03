// lib/features/monitoreo/detalle_visita_page.dart
// Detalle de una visita (solo lectura): datos, guardias marcados con foto en
// vivo y novedades con su foto. Las fotos usan URL firmada de 60 s.
import 'package:material_ui/material_ui.dart';

import '../../core/tema.dart';
import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../auth/boton_salir.dart';
import 'comunes.dart';
import 'monitoreo_service.dart';

class DetalleVisitaPage extends StatefulWidget {
  final VisitaMonitoreo visita;

  const DetalleVisitaPage({super.key, required this.visita});

  @override
  State<DetalleVisitaPage> createState() => _DetalleVisitaPageState();
}

class _DetalleVisitaPageState extends State<DetalleVisitaPage> {
  final _servicio = const MonitoreoService();

  DetalleVisita? _detalle;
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
      final d = await _servicio.detalleVisita(widget.visita.id);
      if (mounted) setState(() => _detalle = d);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.visita;
    final d = _detalle;
    final tema = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalle de visita'),
        actions: const [BotonSalir()],
      ),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(v.puesto, style: tema.textTheme.headlineSmall),
            const SizedBox(height: 8),
            _datosVisita(context, v),
            const SizedBox(height: 16),
            if (_cargando) const LinearProgressIndicator(),
            if (_error != null) CajaError(_error!, alReintentar: _cargar),
            if (d != null) ...[
              AvisosDatos(d.avisos),
              Text(
                'Guardias marcados (${d.asistencias.length})',
                style: tema.textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              if (d.asistencias.isEmpty)
                const Text('No hay guardias marcados en esta visita.'),
              for (final a in d.asistencias) _asistencia(context, a),
              const SizedBox(height: 16),
              Text(
                'Novedades (${d.novedades.length})',
                style: tema.textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              if (d.novedades.isEmpty)
                const Text('Sin novedades en esta visita.'),
              for (final n in d.novedades) _novedad(context, n),
            ],
          ],
        ),
      ),
    );
  }

  Widget _datosVisita(BuildContext context, VisitaMonitoreo v) {
    Widget fila(String etiqueta, String valor) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(width: 110, child: Text(etiqueta)),
          Expanded(
            child: Text(
              valor,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            fila('Estado', v.estadoTexto),
            fila('Supervisor', v.supervisor),
            fila('Llegada', momentoHonduras(v.llegadaEn)),
            fila(
              'Salida',
              v.salidaEn == null ? '—' : momentoHonduras(v.salidaEn!),
            ),
            fila('Minutos', '${v.minutos()} min'),
            if (!v.enCurso)
              for (final d in v.detalles)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      Icon(
                        d.cumple ? Icons.check_circle : Icons.cancel,
                        size: 18,
                        color: d.cumple
                            ? context.estados.ok
                            : context.estados.alerta,
                      ),
                      const SizedBox(width: 6),
                      Expanded(child: Text(d.texto)),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _asistencia(BuildContext context, AsistenciaDetalle a) {
    final esquema = Theme.of(context).colorScheme;
    final est = context.estados;
    final color = switch (a.estado) {
      'asistio' => est.ok,
      'tardo' => est.tarde,
      'no_asistio' => est.alerta,
      _ => est.neutro,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (a.fotoRuta != null)
              MiniaturaEvidencia(ruta: a.fotoRuta!, titulo: a.guardia)
            else
              const SizedBox(
                width: 64,
                height: 64,
                child: Icon(Icons.no_photography_outlined),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    a.guardia,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    a.estadoTexto,
                    style: TextStyle(color: color, fontWeight: FontWeight.w600),
                  ),
                  if (a.motivoAusencia != null)
                    Text('Motivo: ${a.motivoAusencia}'),
                  if (a.sinCarnet)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Chip(
                        avatar: Icon(
                          Icons.badge_outlined,
                          size: 16,
                          color: esquema.onErrorContainer,
                        ),
                        label: Text(
                          'Sin carnet',
                          style: TextStyle(color: esquema.onErrorContainer),
                        ),
                        backgroundColor: esquema.errorContainer,
                        side: BorderSide.none,
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _novedad(BuildContext context, NovedadDetalle n) {
    final esquema = Theme.of(context).colorScheme;
    final colorTexto = n.grave ? esquema.onErrorContainer : null;
    return Card(
      color: n.grave ? esquema.errorContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (n.fotoRuta != null) ...[
              MiniaturaEvidencia(ruta: n.fotoRuta!, titulo: 'Novedad'),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(n.texto, style: TextStyle(color: colorTexto)),
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (n.creadoEn != null) momentoHonduras(n.creadoEn!),
                      if (n.grave) 'Grave',
                    ].join(' · '),
                    style: TextStyle(
                      color: colorTexto,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Miniatura de una foto del bucket 'evidencias'. Al tocarla se abre en
/// grande (con una URL firmada nueva, porque duran 60 s).
class MiniaturaEvidencia extends StatefulWidget {
  final String ruta;
  final String titulo;

  const MiniaturaEvidencia({
    super.key,
    required this.ruta,
    required this.titulo,
  });

  @override
  State<MiniaturaEvidencia> createState() => _MiniaturaEvidenciaState();
}

class _MiniaturaEvidenciaState extends State<MiniaturaEvidencia> {
  late final Future<String> _url = const MonitoreoService().urlEvidencia(
    widget.ruta,
  );

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                FotoAmpliadaPage(ruta: widget.ruta, titulo: widget.titulo),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: 64,
            height: 64,
            child: FutureBuilder<String>(
              future: _url,
              builder: (context, snap) {
                if (snap.hasError) {
                  return Tooltip(
                    message: mensajeDeError(snap.error!),
                    child: ColoredBox(
                      color: esquema.errorContainer,
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: esquema.onErrorContainer,
                      ),
                    ),
                  );
                }
                if (!snap.hasData) {
                  return ColoredBox(
                    color: esquema.surfaceContainerHighest,
                    child: const Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }
                return Image.network(
                  snap.data!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      const Icon(Icons.broken_image_outlined),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class FotoAmpliadaPage extends StatefulWidget {
  final String ruta;
  final String titulo;

  const FotoAmpliadaPage({super.key, required this.ruta, required this.titulo});

  @override
  State<FotoAmpliadaPage> createState() => _FotoAmpliadaPageState();
}

class _FotoAmpliadaPageState extends State<FotoAmpliadaPage> {
  late final Future<String> _url = const MonitoreoService().urlEvidencia(
    widget.ruta,
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.titulo),
      ),
      body: FutureBuilder<String>(
        future: _url,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  mensajeDeError(snap.error!),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            );
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return InteractiveViewer(
            maxScale: 5,
            child: Center(
              child: Image.network(
                snap.data!,
                errorBuilder: (_, _, _) => const Text(
                  'No se pudo cargar la foto.',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
