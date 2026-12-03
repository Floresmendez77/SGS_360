// lib/features/mapa/mapa_page.dart
// Mapa (jefe_operaciones, monitoreo y gerencia) con flutter_map y mosaicos
// de OpenStreetMap (sin llave ni costo):
// - Un círculo por puesto con su radio en metros: verde si tuvo visita,
//   rojo si no.
// - Un marcador por persona con su ÚLTIMO escaneo del día (supervisor o
//   jefe regional, ícono distinto). No hay seguimiento continuo.
// - Al tocar un marcador o un puesto, tarjeta inferior con el detalle.
// - Selector de fecha y refrescar; se encuadra para que quepan todas las
//   personas (o los puestos si no hay personas).
// Si los mosaicos no bajan (sin internet o emulador), el mapa sigue
// mostrando círculos y marcadores sobre fondo gris.
// En escritorio (Paso 17): mapa a pantalla completa y, a la derecha, un
// panel con el detalle o la lista de personas y puestos.
import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/responsivo.dart';
import '../../core/tema.dart';
import '../reportes/reportes_widgets.dart' show SelectorFecha;
import 'mapa_service.dart';

class MapaPage extends StatefulWidget {
  const MapaPage({super.key});

  @override
  State<MapaPage> createState() => _MapaPageState();
}

class _MapaPageState extends State<MapaPage> {
  final _servicio = const MapaService();
  final _mapa = MapController();
  final _toqueCirculo = LayerHitNotifier<String>(null);

  late final String _hoy = hoyHonduras();
  late String _fecha = _hoy;
  List<UbicacionPersona> _personas = [];
  List<PuestoMapa> _puestos = [];
  bool _cargando = true;
  String? _error;
  bool _mapaListo = false;
  bool _sinMosaicos = false;

  UbicacionPersona? _persona;
  PuestoMapa? _puesto;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _toqueCirculo.dispose();
    _mapa.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final r = await Future.wait([
        _servicio.ultimasUbicaciones(_fecha),
        _servicio.puestos(_fecha),
      ]);
      if (!mounted) return;
      setState(() {
        _personas = r[0] as List<UbicacionPersona>;
        _puestos = r[1] as List<PuestoMapa>;
        _persona = null;
        _puesto = null;
      });
      _encuadrar();
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _encuadrar() {
    if (!_mapaListo) return;
    final puntos = puntosParaEncuadre(_personas, _puestos);
    try {
      if (puntos.isEmpty) {
        _mapa.move(centroHonduras, 7);
      } else if (puntos.length == 1) {
        _mapa.move(puntos.first, 15);
      } else {
        _mapa.fitCamera(
          CameraFit.coordinates(
            coordinates: puntos,
            padding: const EdgeInsets.fromLTRB(48, 120, 48, 200),
            maxZoom: 16,
          ),
        );
      }
    } catch (_) {
      // Si el mapa aún no tiene tamaño, se queda donde está.
    }
  }

  void _alFallarMosaico(TileImage _, Object _, StackTrace? _) {
    if (_sinMosaicos) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _sinMosaicos = true);
    });
  }

  void _tocarCirculo() {
    final ids = _toqueCirculo.value?.hitValues ?? const <String>[];
    if (ids.isEmpty) return;
    final p = _puestos.where((x) => x.puestoId == ids.first);
    if (p.isEmpty) return;
    setState(() {
      _puesto = p.first;
      _persona = null;
    });
  }

  void _seleccionar({UbicacionPersona? persona, PuestoMapa? puesto}) {
    setState(() {
      _persona = persona;
      _puesto = puesto;
    });
    final punto = persona?.punto ?? puesto?.punto;
    if (punto != null && _mapaListo) _mapa.move(punto, 15);
  }

  /// Panel lateral de escritorio: detalle o lista de personas y puestos.
  Widget _panelLateral(BuildContext context) {
    final tema = Theme.of(context);
    final est = context.estados;
    return Material(
      color: tema.colorScheme.surfaceContainerLow,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (_persona != null || _puesto != null) ...[
            _tarjeta(context),
            const SizedBox(height: 12),
          ],
          Text(
            'Personas (${_personas.length})',
            style: tema.textTheme.titleMedium,
          ),
          if (_personas.isEmpty)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('Sin escaneos en esta fecha.'),
            ),
          for (final u in _personas)
            ListTile(
              dense: true,
              selected: _persona?.usuarioId == u.usuarioId,
              leading: Icon(u.esJefe ? Icons.shield : Icons.directions_walk),
              title: Text(u.nombre),
              subtitle: Text(
                '${u.puestoNombre ?? 'sin puesto'}'
                '${u.momento == null ? '' : ' · ${momentoHonduras(u.momento!)}'}',
              ),
              onTap: u.punto == null ? null : () => _seleccionar(persona: u),
            ),
          const SizedBox(height: 12),
          Text(
            'Puestos (${_puestos.length})',
            style: tema.textTheme.titleMedium,
          ),
          for (final p in _puestos)
            ListTile(
              dense: true,
              selected: _puesto?.puestoId == p.puestoId,
              leading: Icon(
                p.sinVisita ? Icons.location_off : Icons.location_on,
                color: p.sinVisita ? est.alerta : est.ok,
              ),
              title: Text(p.nombre),
              subtitle: Text(
                p.sinVisita ? 'Sin visita' : '${p.visitas} visita(s)',
              ),
              onTap: p.punto == null ? null : () => _seleccionar(puesto: p),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final est = context.estados;
    final escritorio = context.esEscritorio;
    final mapa = _mapaConControles(context, est, escritorio);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mapa'),
        actions: [
          IconButton(
            tooltip: 'Refrescar',
            onPressed: _cargando ? null : _cargar,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: escritorio
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: mapa),
                const VerticalDivider(width: 1),
                SizedBox(width: 360, child: _panelLateral(context)),
              ],
            )
          : mapa,
    );
  }

  Widget _mapaConControles(
    BuildContext context,
    ColoresEstado est,
    bool escritorio,
  ) {
    return Stack(
      children: [
        FlutterMap(
          mapController: _mapa,
          options: MapOptions(
            initialCenter: centroHonduras,
            initialZoom: 7,
            backgroundColor: const Color(0xFFD6D9DE),
            onMapReady: () {
              _mapaListo = true;
              _encuadrar();
            },
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.sgs.sgs_controlador_360',
              maxZoom: 19,
              errorTileCallback: _alFallarMosaico,
            ),
            GestureDetector(
              onTap: _tocarCirculo,
              child: CircleLayer<String>(
                hitNotifier: _toqueCirculo,
                circles: [
                  for (final p in _puestos)
                    if (p.punto != null) _circulo(p, est),
                ],
              ),
            ),
            MarkerLayer(
              markers: [
                for (final u in _personas)
                  if (u.punto != null) _marcador(context, u),
              ],
            ),
            // Atribución obligatoria de OpenStreetMap, siempre visible.
            // (Reemplazo actual de RichAttributionWidget, obsoleto en
            // flutter_map 8.)
            SimpleAttributionLayer.singleLink(
              text: '© OpenStreetMap contributors',
            ),
          ],
        ),
        // Controles y avisos arriba.
        Positioned(
          left: 8,
          right: 8,
          top: 8,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Material(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(12),
                    child: SelectorFecha(
                      fecha: _fecha,
                      hoy: _hoy,
                      habilitado: !_cargando,
                      alCambiar: (f) {
                        setState(() => _fecha = f);
                        _cargar();
                      },
                    ),
                  ),
                  const Spacer(),
                  _Leyenda(est: est),
                ],
              ),
              const SizedBox(height: 6),
              const _Aviso(
                icono: Icons.info_outline,
                texto:
                    'Se muestra el último escaneo de cada persona; no hay '
                    'seguimiento continuo.',
              ),
              if (_cargando) const LinearProgressIndicator(),
              if (_error != null)
                _Aviso(
                  icono: Icons.error_outline,
                  texto: _error!,
                  error: true,
                  accion: TextButton(
                    onPressed: _cargar,
                    child: const Text('Reintentar'),
                  ),
                ),
              if (_sinMosaicos)
                const _Aviso(
                  icono: Icons.cloud_off,
                  texto:
                      'No se pudo cargar el fondo del mapa. Se muestran '
                      'solo los puestos y las personas.',
                ),
              if (!_cargando &&
                  _error == null &&
                  _personas.isEmpty &&
                  _puestos.isEmpty)
                const _Aviso(
                  icono: Icons.location_off,
                  texto: 'No hay puestos ni escaneos para esa fecha.',
                ),
            ],
          ),
        ),
        if (!escritorio && (_persona != null || _puesto != null))
          Positioned(left: 8, right: 8, bottom: 36, child: _tarjeta(context)),
      ],
    );
  }

  CircleMarker<String> _circulo(PuestoMapa p, ColoresEstado est) {
    final c = colorCirculoPuesto(p.sinVisita, est);
    return CircleMarker<String>(
      point: p.punto!,
      radius: p.radioMetros > 0 ? p.radioMetros : 30,
      useRadiusInMeter: true,
      color: c.relleno,
      borderColor: c.borde,
      borderStrokeWidth: 2,
      hitValue: p.puestoId,
    );
  }

  Marker _marcador(BuildContext context, UbicacionPersona u) {
    final esquema = Theme.of(context).colorScheme;
    final color = u.esJefe ? const Color(0xFF6A1B9A) : ColoresSgs.azul;
    final seleccionado = _persona?.usuarioId == u.usuarioId;
    return Marker(
      point: u.punto!,
      width: 110,
      height: 64,
      alignment: Alignment.topCenter,
      child: GestureDetector(
        onTap: () => setState(() {
          _persona = u;
          _puesto = null;
        }),
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: esquema.surface,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: color, width: seleccionado ? 2 : 1),
              ),
              child: Text(
                nombreCorto(u.nombre),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: esquema.onSurface,
                ),
              ),
            ),
            Icon(
              u.esJefe ? Icons.shield : Icons.directions_walk,
              color: color,
              size: seleccionado ? 36 : 30,
              shadows: const [Shadow(color: Colors.white, blurRadius: 6)],
            ),
          ],
        ),
      ).conCursorDeMano(),
    );
  }

  Widget _tarjeta(BuildContext context) {
    final tema = Theme.of(context);
    final u = _persona;
    final p = _puesto;
    final List<Widget> lineas;
    final String titulo;
    final IconData icono;
    if (u != null) {
      titulo = u.nombre;
      icono = u.esJefe ? Icons.shield : Icons.directions_walk;
      lineas = [
        Text(
          '${u.rolTexto}'
          '${u.codigoEmpleado.isEmpty ? '' : ' · ${u.codigoEmpleado}'}',
        ),
        Text('Puesto: ${u.puestoNombre ?? 'sin puesto'}'),
        Text(
          '${u.momento == null ? 'Sin hora' : '${textoHace(u.momento!)} '
                    '(${momentoHonduras(u.momento!)})'} · '
          '${textoOrigen(u.origen)}',
        ),
      ];
    } else {
      titulo = p!.nombre;
      icono = Icons.location_on;
      final ult = p.ultimaVisitaEn;
      lineas = [
        Text(
          p.sinVisita
              ? 'Sin visita en esta fecha'
              : '${p.visitas} visita(s) en esta fecha',
          style: TextStyle(
            color: p.sinVisita ? context.estados.alerta : context.estados.ok,
          ),
        ),
        if (ult != null)
          Text('Última visita: ${textoHace(ult)} (${momentoHonduras(ult)})'),
        Text('Radio: ${p.radioMetros.round()} m'),
      ];
    }
    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Icon(icono, color: tema.colorScheme.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(titulo, style: tema.textTheme.titleMedium),
                  ),
                  ...lineas,
                ],
              ),
            ),
            IconButton(
              tooltip: 'Cerrar',
              onPressed: () => setState(() {
                _persona = null;
                _puesto = null;
              }),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }
}

class _Aviso extends StatelessWidget {
  final IconData icono;
  final String texto;
  final bool error;
  final Widget? accion;

  const _Aviso({
    required this.icono,
    required this.texto,
    this.error = false,
    this.accion,
  });

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final fondo = error ? esquema.errorContainer : esquema.surface;
    final color = error ? esquema.onErrorContainer : esquema.onSurface;
    return Card(
      color: fondo.withValues(alpha: 0.95),
      margin: const EdgeInsets.only(bottom: 4),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          children: [
            Icon(icono, size: 18, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(texto, style: TextStyle(color: color, fontSize: 12)),
            ),
            ?accion,
          ],
        ),
      ),
    );
  }
}

class _Leyenda extends StatelessWidget {
  final ColoresEstado est;

  const _Leyenda({required this.est});

  @override
  Widget build(BuildContext context) {
    Widget item(Widget icono, String texto) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icono,
          const SizedBox(width: 4),
          Text(texto, style: const TextStyle(fontSize: 11)),
        ],
      ),
    );
    Widget punto(Color c) => Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.35),
        shape: BoxShape.circle,
        border: Border.all(color: c, width: 2),
      ),
    );
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            item(punto(est.ok), 'Con visita'),
            item(punto(est.alerta), 'Sin visita'),
            item(
              const Icon(
                Icons.directions_walk,
                size: 14,
                color: ColoresSgs.azul,
              ),
              'Supervisor',
            ),
            item(
              const Icon(Icons.shield, size: 14, color: Color(0xFF6A1B9A)),
              'Jefe regional',
            ),
          ],
        ),
      ),
    );
  }
}
