// lib/features/admin/admin_service.dart
// Administración de puestos y regiones (migración 010). Roles: monitoreo y
// jefe_operaciones.
// - crear_region, regiones_admin.
// - crear_puesto, editar_puesto, cambiar_estado_puesto, puestos_admin.
// - puesto_qr / regenerar_qr_puesto: contenido del QR del puesto, que se
//   dibuja TAL CUAL.
// La dotación se cambia con fijar_dotacion (servicio de dotación).
// El servidor valida todo; las validaciones de aquí solo avisan antes.
import '../../core/supabase.dart';

const minNombrePuesto = 3;
const maxNombrePuesto = 80;
const minRadio = 10;
const maxRadio = 500;
const minTiempoMinimo = 1;
const maxTiempoMinimo = 240;
const minDotacionPuesto = 0;
const maxDotacionPuesto = 500;

// ---------- Validaciones del formulario ----------

String? validarNombrePuesto(String texto) {
  final n = texto.trim().length;
  return n < minNombrePuesto || n > maxNombrePuesto
      ? 'El nombre debe tener de $minNombrePuesto a $maxNombrePuesto '
            'caracteres.'
      : null;
}

String? _entre(String texto, int min, int max, String que) {
  final n = int.tryParse(texto.trim());
  return n == null || n < min || n > max
      ? '$que: escribe un número entero de $min a $max.'
      : null;
}

String? validarRadio(String texto) =>
    _entre(texto, minRadio, maxRadio, 'Radio en metros');

String? validarTiempoMinimo(String texto) =>
    _entre(texto, minTiempoMinimo, maxTiempoMinimo, 'Tiempo mínimo');

String? validarDotacionPuesto(String texto) =>
    _entre(texto, minDotacionPuesto, maxDotacionPuesto, 'Dotación');

/// Número decimal que acepta coma o punto ("14,0723" o "14.0723").
double? leerCoordenada(String texto) {
  final t = texto.trim().replaceAll(',', '.');
  if (t.isEmpty) return null;
  final n = double.tryParse(t);
  return n == null || n.isNaN || n.isInfinite ? null : n;
}

String? validarLatitud(String texto) {
  final n = leerCoordenada(texto);
  return n == null || n < -90 || n > 90
      ? 'Latitud no válida (de -90 a 90).'
      : null;
}

String? validarLongitud(String texto) {
  final n = leerCoordenada(texto);
  return n == null || n < -180 || n > 180
      ? 'Longitud no válida (de -180 a 180).'
      : null;
}

/// Contenido del QR del puesto: el texto TAL CUAL de puesto_qr (o null si
/// viene vacío).
String? contenidoQrPuesto(String? texto) =>
    texto == null || texto.trim().isEmpty ? null : texto;

// ---------- Modelos ----------

class PuestoAdmin {
  final String puestoId;
  final String nombre;
  final String? regionId;
  final String regionNombre;
  final double? latitud;
  final double? longitud;
  final int radioMetros;
  final int tiempoMinimoMinutos;
  final int dotacionRequerida;
  final int rondaMinutos;
  final bool activo;
  final int guardiasAsignados;
  final int puntosControl;

  const PuestoAdmin({
    required this.puestoId,
    required this.nombre,
    required this.regionId,
    required this.regionNombre,
    required this.latitud,
    required this.longitud,
    required this.radioMetros,
    required this.tiempoMinimoMinutos,
    required this.dotacionRequerida,
    required this.rondaMinutos,
    required this.activo,
    required this.guardiasAsignados,
    required this.puntosControl,
  });

  factory PuestoAdmin.desdeFila(Map<String, dynamic> f) => PuestoAdmin(
    puestoId: '${f['puesto_id']}',
    nombre: '${f['nombre'] ?? 'Puesto sin nombre'}',
    regionId: _textoONulo(f['region_id']),
    regionNombre: _textoONulo(f['region_nombre']) ?? 'Sin región',
    latitud: _doble(f['latitud']),
    longitud: _doble(f['longitud']),
    radioMetros: _entero(f['radio_metros']),
    tiempoMinimoMinutos: _entero(f['tiempo_minimo_minutos']),
    dotacionRequerida: _entero(f['dotacion_requerida']),
    rondaMinutos: _entero(f['ronda_minutos']),
    activo: f['activo'] == true,
    guardiasAsignados: _entero(f['guardias_asignados']),
    puntosControl: _entero(f['puntos_control']),
  );
}

class RegionAdmin {
  final String regionId;
  final String nombre;
  final bool activa;
  final int puestos;

  const RegionAdmin({
    required this.regionId,
    required this.nombre,
    required this.activa,
    required this.puestos,
  });

  factory RegionAdmin.desdeFila(Map<String, dynamic> f) => RegionAdmin(
    regionId: '${f['region_id']}',
    nombre: '${f['nombre'] ?? 'Región sin nombre'}',
    activa: f['activa'] == true,
    puestos: _entero(f['puestos']),
  );
}

/// Puestos agrupados por región (regiones y puestos por nombre). Sin
/// `mostrarInactivos`, los puestos inactivos no aparecen.
List<({String region, List<PuestoAdmin> puestos})> agruparPorRegion(
  List<PuestoAdmin> lista, {
  bool mostrarInactivos = false,
}) {
  final grupos = <String, List<PuestoAdmin>>{};
  for (final p in lista) {
    if (!p.activo && !mostrarInactivos) continue;
    grupos.putIfAbsent(p.regionNombre, () => []).add(p);
  }
  final regiones = grupos.keys.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return [
    for (final r in regiones)
      (
        region: r,
        puestos: grupos[r]!
          ..sort(
            (a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()),
          ),
      ),
  ];
}

// ---------- Servicio ----------

class AdminService {
  const AdminService();

  Future<List<PuestoAdmin>> puestos() async {
    final filas = await supabase.rpc('puestos_admin');
    return [
      for (final f in filas as List)
        PuestoAdmin.desdeFila(Map<String, dynamic>.from(f as Map)),
    ];
  }

  Future<List<RegionAdmin>> regiones() async {
    final filas = await supabase.rpc('regiones_admin');
    return [
      for (final f in filas as List)
        RegionAdmin.desdeFila(Map<String, dynamic>.from(f as Map)),
    ]..sort((a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()));
  }

  Future<String> crearRegion(String nombre) async {
    final id = await supabase.rpc(
      'crear_region',
      params: {'p_nombre': nombre.trim()},
    );
    return '$id';
  }

  Future<String> crearPuesto({
    required String nombre,
    required String regionId,
    required double latitud,
    required double longitud,
    required int radioMetros,
    required int tiempoMinimo,
    required int dotacion,
  }) async {
    final id = await supabase.rpc(
      'crear_puesto',
      params: {
        'p_nombre': nombre.trim(),
        'p_region_id': regionId,
        'p_latitud': latitud,
        'p_longitud': longitud,
        'p_radio_metros': radioMetros,
        'p_tiempo_minimo': tiempoMinimo,
        'p_dotacion': dotacion,
      },
    );
    return '$id';
  }

  Future<void> editarPuesto({
    required String puestoId,
    required String nombre,
    required String regionId,
    required double latitud,
    required double longitud,
    required int radioMetros,
    required int tiempoMinimo,
  }) async {
    await supabase.rpc(
      'editar_puesto',
      params: {
        'p_puesto_id': puestoId,
        'p_nombre': nombre.trim(),
        'p_region_id': regionId,
        'p_latitud': latitud,
        'p_longitud': longitud,
        'p_radio_metros': radioMetros,
        'p_tiempo_minimo': tiempoMinimo,
      },
    );
  }

  Future<void> cambiarEstado(String puestoId, {required bool activo}) async {
    await supabase.rpc(
      'cambiar_estado_puesto',
      params: {'p_puesto_id': puestoId, 'p_activo': activo},
    );
  }

  Future<String> qr(String puestoId) async {
    final r = await supabase.rpc(
      'puesto_qr',
      params: {'p_puesto_id': puestoId},
    );
    return '${r ?? ''}';
  }

  Future<String> regenerarQr(String puestoId) async {
    final r = await supabase.rpc(
      'regenerar_qr_puesto',
      params: {'p_puesto_id': puestoId},
    );
    return '${r ?? ''}';
  }
}

int _entero(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

double? _doble(Object? v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

String? _textoONulo(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}
