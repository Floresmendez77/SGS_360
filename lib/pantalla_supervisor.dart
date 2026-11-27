// lib/pantalla_supervisor.dart
// Ruta de hoy del supervisor: registrar llegada con GPS (sin QR) o abrir
// la visita en curso de ese puesto.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'pantalla_visita.dart';

class _Aviso implements Exception {
  final String mensaje;
  _Aviso(this.mensaje);
}

class PantallaSupervisor extends StatefulWidget {
  const PantallaSupervisor({super.key});

  @override
  State<PantallaSupervisor> createState() => _PantallaSupervisorState();
}

class _PantallaSupervisorState extends State<PantallaSupervisor> {
  final _db = Supabase.instance.client;

  List<Map<String, dynamic>> _paradas = [];
  // puesto_id -> id de la visita en curso de hoy
  Map<String, String> _visitaPorPuesto = {};
  bool _cargando = true;
  String? _errorCarga;
  String? _puestoEnProceso;

  @override
  void initState() {
    super.initState();
    _cargarRuta();
  }

  Future<void> _cargarRuta() async {
    setState(() {
      _cargando = true;
      _errorCarga = null;
    });
    try {
      final uid = _db.auth.currentUser!.id;
      final hoy = hoyHonduras();

      final ruta = await _db
          .from('ruta_diaria')
          .select('orden, puesto_id')
          .eq('supervisor_id', uid)
          .eq('fecha', hoy)
          .order('orden', ascending: true);

      final ids = ruta.map((r) => r['puesto_id'] as String).toList();
      final nombres = <String, String>{};
      if (ids.isNotEmpty) {
        final puestos =
            await _db.from('puestos').select('id, nombre').inFilter('id', ids);
        for (final p in puestos) {
          nombres[p['id'] as String] = p['nombre'] as String;
        }
      }

      // Visitas en curso de hoy (el día de Honduras empieza a las 06:00 UTC).
      final visitas = await _db
          .from('visitas')
          .select('id, puesto_id')
          .eq('supervisor_id', uid)
          .eq('estado', 'en_curso')
          .gte('llegada_en', '${hoy}T06:00:00Z');
      _visitaPorPuesto = {
        for (final v in visitas) v['puesto_id'] as String: v['id'] as String
      };

      _paradas = ruta
          .map((r) => {
                'orden': r['orden'],
                'puesto_id': r['puesto_id'],
                'nombre': nombres[r['puesto_id']] ?? '(puesto no visible)',
              })
          .toList();
    } on PostgrestException catch (e) {
      _errorCarga = e.message;
    } catch (e) {
      _errorCarga = 'No se pudo cargar la ruta: $e';
    }
    if (mounted) setState(() => _cargando = false);
  }

  Future<Position> _obtenerUbicacion() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw _Aviso('Activa el GPS del celular.');
    }
    var permiso = await Geolocator.checkPermission();
    if (permiso == LocationPermission.denied) {
      permiso = await Geolocator.requestPermission();
    }
    if (permiso == LocationPermission.denied) {
      throw _Aviso('Sin permiso de ubicación.');
    }
    if (permiso == LocationPermission.deniedForever) {
      throw _Aviso(
          'El permiso de ubicación está bloqueado. Actívalo en Ajustes del celular.');
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );
  }

  Future<void> _registrarLlegada(String puestoId) async {
    setState(() => _puestoEnProceso = puestoId);
    String mensaje;
    try {
      final pos = await _obtenerUbicacion();
      await _db.rpc('registrar_llegada', params: {
        'p_puesto_id': puestoId,
        'p_latitud': pos.latitude,
        'p_longitud': pos.longitude,
      });
      mensaje = 'Llegada registrada.';
    } on _Aviso catch (e) {
      mensaje = e.mensaje;
    } on PostgrestException catch (e) {
      mensaje = e.message; // mensaje de la base, ej. "fuera del radio"
    } on TimeoutException {
      mensaje = 'No se pudo obtener la ubicación a tiempo. Intenta de nuevo.';
    } catch (e) {
      mensaje = 'Error: $e';
    }
    if (!mounted) return;
    setState(() => _puestoEnProceso = null);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(mensaje)));
    await _cargarRuta(); // el botón pasa a "Abrir visita" si quedó en curso
  }

  Future<void> _abrirVisita(String puestoId, String nombre) async {
    final visitaId = _visitaPorPuesto[puestoId];
    if (visitaId == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PantallaVisita(
          visitaId: visitaId,
          puestoId: puestoId,
          puestoNombre: nombre,
        ),
      ),
    );
    if (mounted) await _cargarRuta(); // la visita pudo terminarse
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _cargarRuta,
      child: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _errorCarga != null
              ? ListView(
                  padding: const EdgeInsets.all(16),
                  children: [Text(_errorCarga!)],
                )
              : _paradas.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(16),
                      children: const [Text('No tienes ruta asignada para hoy.')],
                    )
                  : ListView(
                      padding: const EdgeInsets.all(12),
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                          child: Text(
                            'Ruta de hoy',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                        ),
                        for (final p in _paradas) _tarjetaParada(p),
                      ],
                    ),
    );
  }

  Widget _tarjetaParada(Map<String, dynamic> p) {
    final id = p['puesto_id'] as String;
    final nombre = p['nombre'] as String;
    final enProceso = _puestoEnProceso == id;
    final hayVisita = _visitaPorPuesto.containsKey(id);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(child: Text('${p['orden']}')),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(nombre, style: Theme.of(context).textTheme.titleMedium),
                      if (hayVisita) const Text('Visita en curso'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: enProceso
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : hayVisita
                      ? FilledButton.tonal(
                          onPressed: _puestoEnProceso == null
                              ? () => _abrirVisita(id, nombre)
                              : null,
                          child: const Text('Abrir visita'),
                        )
                      : FilledButton(
                          onPressed: _puestoEnProceso == null
                              ? () => _registrarLlegada(id)
                              : null,
                          child: const Text('Registrar llegada'),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
