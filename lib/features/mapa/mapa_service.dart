// lib/features/mapa/mapa_service.dart
// Datos del mapa (migración 009). Roles: jefe_operaciones, monitoreo y
// gerencia.
// - ultimas_ubicaciones(p_fecha): una fila por persona (supervisores y jefes
//   regionales) con su ÚLTIMO escaneo del día. No hay rastreo continuo.
// - puestos_mapa(p_fecha): puestos con su radio y si tuvieron visita.
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart' show Color;

import '../../core/supabase.dart';
import '../../core/tema.dart';

/// Centro de Honduras, por si no hay ningún punto.
const centroHonduras = LatLng(14.8, -86.8);

class UbicacionPersona {
  final String usuarioId;
  final String nombre;
  final String codigoEmpleado;
  final String rol; // supervisor | jefe_regional
  final String? regionId;
  final String? puestoId;
  final String? puestoNombre;
  final double? latitud;
  final double? longitud;
  final DateTime? momento; // UTC, hora del servidor
  final String origen; // visita | ronda
  final double? puestoLatitud;
  final double? puestoLongitud;
  final double? radioMetros;

  const UbicacionPersona({
    required this.usuarioId,
    required this.nombre,
    required this.codigoEmpleado,
    required this.rol,
    required this.regionId,
    required this.puestoId,
    required this.puestoNombre,
    required this.latitud,
    required this.longitud,
    required this.momento,
    required this.origen,
    required this.puestoLatitud,
    required this.puestoLongitud,
    required this.radioMetros,
  });

  factory UbicacionPersona.desdeFila(Map<String, dynamic> f) =>
      UbicacionPersona(
        usuarioId: '${f['usuario_id']}',
        nombre: '${f['nombre'] ?? '(nombre no disponible)'}',
        codigoEmpleado: '${f['codigo_empleado'] ?? ''}',
        rol: '${f['rol'] ?? ''}',
        regionId: _textoONulo(f['region_id']),
        puestoId: _textoONulo(f['puesto_id']),
        puestoNombre: _textoONulo(f['puesto_nombre']),
        latitud: _doble(f['latitud']),
        longitud: _doble(f['longitud']),
        momento: DateTime.tryParse('${f['momento']}')?.toUtc(),
        origen: '${f['origen'] ?? ''}',
        puestoLatitud: _doble(f['puesto_latitud']),
        puestoLongitud: _doble(f['puesto_longitud']),
        radioMetros: _doble(f['radio_metros']),
      );

  bool get esJefe => rol == 'jefe_regional';

  LatLng? get punto =>
      latitud == null || longitud == null ? null : LatLng(latitud!, longitud!);

  String get rolTexto => esJefe ? 'Jefe regional' : 'Supervisor';
}

class PuestoMapa {
  final String puestoId;
  final String nombre;
  final String? regionId;
  final double? latitud;
  final double? longitud;
  final double radioMetros;
  final int visitas;
  final DateTime? ultimaVisitaEn; // UTC
  final bool sinVisita;

  const PuestoMapa({
    required this.puestoId,
    required this.nombre,
    required this.regionId,
    required this.latitud,
    required this.longitud,
    required this.radioMetros,
    required this.visitas,
    required this.ultimaVisitaEn,
    required this.sinVisita,
  });

  factory PuestoMapa.desdeFila(Map<String, dynamic> f) => PuestoMapa(
    puestoId: '${f['puesto_id']}',
    nombre: '${f['nombre'] ?? 'Puesto sin nombre'}',
    regionId: _textoONulo(f['region_id']),
    latitud: _doble(f['latitud']),
    longitud: _doble(f['longitud']),
    radioMetros: _doble(f['radio_metros']) ?? 0,
    visitas: f['visitas'] is num
        ? (f['visitas'] as num).toInt()
        : int.tryParse('${f['visitas']}') ?? 0,
    ultimaVisitaEn: DateTime.tryParse('${f['ultima_visita_en']}')?.toUtc(),
    sinVisita: f['sin_visita'] == true,
  );

  LatLng? get punto =>
      latitud == null || longitud == null ? null : LatLng(latitud!, longitud!);
}

// ---------- Lógica de presentación ----------

/// Colores del círculo de un puesto: verde si tuvo visita, rojo si no.
/// Devuelve (relleno semitransparente, borde).
({Color relleno, Color borde}) colorCirculoPuesto(
  bool sinVisita,
  ColoresEstado est,
) {
  final base = sinVisita ? est.alerta : est.ok;
  return (relleno: base.withValues(alpha: 0.25), borde: base);
}

/// "hace un momento", "hace X min", "hace X h" o "hace X h Y min",
/// comparando la hora del servidor (`momento`) con `ahora`.
String textoHace(DateTime momento, [DateTime? ahora]) {
  final d = (ahora ?? DateTime.now()).toUtc().difference(momento.toUtc());
  final min = d.inMinutes;
  if (min < 1) return 'hace un momento';
  if (min < 60) return 'hace $min min';
  final h = min ~/ 60, r = min % 60;
  return r == 0 ? 'hace $h h' : 'hace $h h $r min';
}

/// Nombre corto para la etiqueta del marcador: primer nombre e inicial del
/// segundo nombre o apellido ("Ana María López" → "Ana M.").
String nombreCorto(String nombre) {
  final p = nombre.trim().split(RegExp(r'\s+'));
  if (p.isEmpty || p.first.isEmpty) return '?';
  if (p.length == 1) return p.first;
  return '${p.first} ${p[1][0].toUpperCase()}.';
}

String textoOrigen(String origen) => switch (origen) {
  'visita' => 'Visita',
  'ronda' => 'Ronda',
  _ => origen,
};

/// Puntos para encuadrar el mapa: las personas con ubicación; si no hay
/// ninguna, los puestos; si tampoco, ninguno (se usa el centro de Honduras).
List<LatLng> puntosParaEncuadre(
  List<UbicacionPersona> personas,
  List<PuestoMapa> puestos,
) {
  final p = [for (final u in personas) ?u.punto];
  if (p.isNotEmpty) return p;
  return [for (final x in puestos) ?x.punto];
}

// ---------- Servicio ----------

class MapaService {
  const MapaService();

  Future<List<UbicacionPersona>> ultimasUbicaciones(String fecha) async {
    final filas = await supabase.rpc(
      'ultimas_ubicaciones',
      params: {'p_fecha': fecha},
    );
    return [
      for (final f in filas as List)
        UbicacionPersona.desdeFila(Map<String, dynamic>.from(f as Map)),
    ];
  }

  Future<List<PuestoMapa>> puestos(String fecha) async {
    final filas = await supabase.rpc(
      'puestos_mapa',
      params: {'p_fecha': fecha},
    );
    return [
      for (final f in filas as List)
        PuestoMapa.desdeFila(Map<String, dynamic>.from(f as Map)),
    ];
  }
}

double? _doble(Object? v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

String? _textoONulo(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}
