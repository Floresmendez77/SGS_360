// lib/features/admin/puesto_form_page.dart
// Crear o editar un puesto: nombre, región (solo activas), ubicación
// ("Usar mi ubicación actual" o latitud/longitud a mano), radio, tiempo
// mínimo y dotación. En edición, si la dotación cambió, se llama también
// fijar_dotacion. Mini mapa (flutter_map) con el círculo del radio; tocar el
// mapa mueve el punto. Al guardar cierra devolviendo true.
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/responsivo.dart';
import '../../core/errores.dart';
import '../../core/plataforma.dart';
import '../../core/tema.dart';
import '../../core/ubicacion.dart';
import '../dotacion/dotacion_service.dart';
import '../monitoreo/comunes.dart';
import 'admin_service.dart';

class PuestoFormPage extends StatefulWidget {
  /// null = puesto nuevo.
  final PuestoAdmin? puesto;

  const PuestoFormPage({super.key, this.puesto});

  @override
  State<PuestoFormPage> createState() => _PuestoFormPageState();
}

class _PuestoFormPageState extends State<PuestoFormPage> {
  final _servicio = const AdminService();
  late final PuestoAdmin? _p = widget.puesto;

  late final _nombre = TextEditingController(text: _p?.nombre ?? '');
  late final _lat = TextEditingController(text: _coord(_p?.latitud));
  late final _lng = TextEditingController(text: _coord(_p?.longitud));
  late final _radio = TextEditingController(text: '${_p?.radioMetros ?? 50}');
  late final _tiempo = TextEditingController(
    text: '${_p?.tiempoMinimoMinutos ?? 15}',
  );
  late final _dotacion = TextEditingController(
    text: '${_p?.dotacionRequerida ?? 0}',
  );

  List<RegionAdmin> _regiones = [];
  bool _cargando = true;
  String? _errorCarga;
  late String? _regionId = _p?.regionId;

  final _errores = <String, String?>{};
  String? _errorEnvio;
  bool _enviando = false;
  bool _ubicando = false;

  bool get _nuevo => _p == null;

  static String _coord(double? v) => v == null ? '' : v.toStringAsFixed(6);

  @override
  void initState() {
    super.initState();
    for (final c in [_lat, _lng, _radio]) {
      c.addListener(() => setState(() {}));
    }
    _cargarRegiones();
  }

  @override
  void dispose() {
    for (final c in [_nombre, _lat, _lng, _radio, _tiempo, _dotacion]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cargarRegiones() async {
    setState(() {
      _cargando = true;
      _errorCarga = null;
    });
    try {
      final r = await _servicio.regiones();
      if (!mounted) return;
      setState(() {
        _regiones = r.where((x) => x.activa).toList();
        // Si la región actual está inactiva, se muestra igual para no perderla.
        final actual = r.where((x) => x.regionId == _regionId);
        if (actual.isNotEmpty && !actual.first.activa) {
          _regiones = [actual.first, ..._regiones];
        }
      });
    } catch (e) {
      if (mounted) setState(() => _errorCarga = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _usarUbicacion() async {
    setState(() => _ubicando = true);
    try {
      final pos = await obtenerPosicion(para: 'tomar la ubicación del puesto');
      if (!mounted) return;
      _lat.text = pos.latitude.toStringAsFixed(6);
      _lng.text = pos.longitude.toStringAsFixed(6);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Ubicación tomada (±${pos.accuracy.round()} m).'),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(mensajeDeError(e))));
      }
    } finally {
      if (mounted) setState(() => _ubicando = false);
    }
  }

  Future<void> _guardar() async {
    setState(() {
      _errores
        ..['nombre'] = validarNombrePuesto(_nombre.text)
        ..['lat'] = validarLatitud(_lat.text)
        ..['lng'] = validarLongitud(_lng.text)
        ..['radio'] = validarRadio(_radio.text)
        ..['tiempo'] = validarTiempoMinimo(_tiempo.text)
        ..['dotacion'] = validarDotacionPuesto(_dotacion.text);
      _errorEnvio = _regionId == null ? 'Elige una región.' : null;
    });
    if (_errores.values.any((e) => e != null) || _errorEnvio != null) return;

    final lat = leerCoordenada(_lat.text)!;
    final lng = leerCoordenada(_lng.text)!;
    final radio = int.parse(_radio.text.trim());
    final tiempo = int.parse(_tiempo.text.trim());
    final dotacion = int.parse(_dotacion.text.trim());
    setState(() => _enviando = true);
    try {
      final p = _p;
      if (p == null) {
        await _servicio.crearPuesto(
          nombre: _nombre.text,
          regionId: _regionId!,
          latitud: lat,
          longitud: lng,
          radioMetros: radio,
          tiempoMinimo: tiempo,
          dotacion: dotacion,
        );
      } else {
        await _servicio.editarPuesto(
          puestoId: p.puestoId,
          nombre: _nombre.text,
          regionId: _regionId!,
          latitud: lat,
          longitud: lng,
          radioMetros: radio,
          tiempoMinimo: tiempo,
        );
        if (dotacion != p.dotacionRequerida) {
          await const DotacionService().fijarDotacion(
            puestoId: p.puestoId,
            dotacion: dotacion,
          );
        }
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _errorEnvio = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final numeros = [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(3),
    ];
    final coordenada = [
      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\-]')),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(_nuevo ? 'Nuevo puesto' : 'Editar puesto')),
      body: AnchoFormulario(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _nombre,
              enabled: !_enviando,
              maxLength: maxNombrePuesto,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Nombre del puesto',
                errorText: _errores['nombre'],
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 4),
            if (_cargando) const LinearProgressIndicator(),
            if (_errorCarga != null)
              CajaError(_errorCarga!, alReintentar: _cargarRegiones),
            DropdownButtonFormField<String>(
              key: ValueKey('regiones-${_regiones.length}'),
              initialValue: _regiones.any((r) => r.regionId == _regionId)
                  ? _regionId
                  : null,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Región',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final r in _regiones)
                  DropdownMenuItem(
                    value: r.regionId,
                    child: Text(r.activa ? r.nombre : '${r.nombre} (inactiva)'),
                  ),
              ],
              onChanged: _enviando
                  ? null
                  : (v) => setState(() => _regionId = v),
            ),
            const SizedBox(height: 16),
            Text('Ubicación', style: tema.textTheme.titleSmall),
            const SizedBox(height: 6),
            // En la web no se usa el GPS del computador: latitud/longitud a
            // mano o tocando el mapa.
            if (hayGps)
              OutlinedButton.icon(
                onPressed: _enviando || _ubicando ? null : _usarUbicacion,
                icon: _ubicando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location),
                label: const Text('Usar mi ubicación actual'),
              ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _lat,
                    enabled: !_enviando,
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: true,
                      decimal: true,
                    ),
                    inputFormatters: coordenada,
                    decoration: InputDecoration(
                      labelText: 'Latitud',
                      errorText: _errores['lat'],
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _lng,
                    enabled: !_enviando,
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: true,
                      decimal: true,
                    ),
                    inputFormatters: coordenada,
                    decoration: InputDecoration(
                      labelText: 'Longitud',
                      errorText: _errores['lng'],
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _miniMapa(context),
            const SizedBox(height: 16),
            TextField(
              controller: _radio,
              enabled: !_enviando,
              keyboardType: TextInputType.number,
              inputFormatters: numeros,
              decoration: InputDecoration(
                labelText: 'Radio en metros ($minRadio a $maxRadio)',
                helperText:
                    'El supervisor debe estar dentro del radio para marcar '
                    'llegada.',
                helperMaxLines: 2,
                errorText: _errores['radio'],
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _tiempo,
              enabled: !_enviando,
              keyboardType: TextInputType.number,
              inputFormatters: numeros,
              decoration: InputDecoration(
                labelText:
                    'Tiempo mínimo de visita en minutos '
                    '($minTiempoMinimo a $maxTiempoMinimo)',
                errorText: _errores['tiempo'],
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _dotacion,
              enabled: !_enviando,
              keyboardType: TextInputType.number,
              inputFormatters: numeros,
              decoration: InputDecoration(
                labelText:
                    'Dotación requerida ($minDotacionPuesto a '
                    '$maxDotacionPuesto)',
                errorText: _errores['dotacion'],
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            if (_errorEnvio != null) CajaError(_errorEnvio!),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            onPressed: _enviando ? null : _guardar,
            child: _enviando
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(_nuevo ? 'Crear puesto' : 'Guardar cambios'),
          ),
        ),
      ),
    );
  }

  /// Mini mapa con el punto y el círculo del radio. Tocarlo mueve el punto.
  /// Si los mosaicos no bajan, se ve el círculo sobre fondo gris.
  Widget _miniMapa(BuildContext context) {
    final lat = validarLatitud(_lat.text) == null
        ? leerCoordenada(_lat.text)
        : null;
    final lng = validarLongitud(_lng.text) == null
        ? leerCoordenada(_lng.text)
        : null;
    final est = context.estados;
    if (lat == null || lng == null) {
      return Container(
        height: 80,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: est.neutroFondo,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Text('Escribe o toma la ubicación para ver el mapa.'),
      );
    }
    final centro = LatLng(lat, lng);
    final radio = int.tryParse(_radio.text.trim()) ?? 0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 200,
        child: FlutterMap(
          key: ValueKey('${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}'),
          options: MapOptions(
            initialCenter: centro,
            initialZoom: 17,
            backgroundColor: const Color(0xFFD6D9DE),
            onTap: _enviando
                ? null
                : (_, p) {
                    _lat.text = p.latitude.toStringAsFixed(6);
                    _lng.text = p.longitude.toStringAsFixed(6);
                  },
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.sgs.sgs_controlador_360',
              maxZoom: 19,
              errorTileCallback: (_, _, _) {},
            ),
            if (radio > 0)
              CircleLayer(
                circles: [
                  CircleMarker(
                    point: centro,
                    radius: radio.toDouble(),
                    useRadiusInMeter: true,
                    color: ColoresSgs.azul.withValues(alpha: 0.2),
                    borderColor: ColoresSgs.azul,
                    borderStrokeWidth: 2,
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                Marker(
                  point: centro,
                  width: 36,
                  height: 36,
                  alignment: Alignment.topCenter,
                  child: const Icon(
                    Icons.location_on,
                    color: ColoresSgs.azul,
                    size: 36,
                  ),
                ),
              ],
            ),
            SimpleAttributionLayer.singleLink(
              text: '© OpenStreetMap contributors',
            ),
          ],
        ),
      ),
    );
  }
}
