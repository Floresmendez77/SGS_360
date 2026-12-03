// lib/features/bajas/bajas_service.dart
// Bajas de guardias (migración 011).
// - bajas_listar / bajas_resumen: administracion, gerencia, rrhh,
//   jefe_operaciones y monitoreo. Por defecto los últimos 30 días; máximo
//   1 año.
// - revisar_bajas_automaticas: rrhh, administracion, jefe_operaciones y
//   monitoreo. Devuelve cuántas bajas hizo.
// - reactivar_guardia: rrhh y jefe_operaciones. Deja al guardia activo con
//   carnet nuevo; después hay que reasignarlo a un puesto.
import '../../core/fecha_honduras.dart';
import '../../core/supabase.dart';
import '../ausencias/ausencias_service.dart' show diaMes;

const tiposBaja = ['automatica_faltas', 'manual'];

String nombreTipoBaja(String tipo) => switch (tipo) {
  'automatica_faltas' => 'Automática por faltas',
  'manual' => 'Manual',
  _ => tipo,
};

bool puedeReactivar(String rol) => rol == 'rrhh' || rol == 'jefe_operaciones';

bool puedeRevisarBajas(String rol) => const {
  'rrhh',
  'administracion',
  'jefe_operaciones',
  'monitoreo',
}.contains(rol);

/// "pagar hasta DD/MM" (fecha de la baja).
String textoPagarHasta(String fechaBaja) => 'pagar hasta ${diaMes(fechaBaja)}';

const _maxMotivoCorto = 30;

/// Motivo corto para tablas: las automáticas dicen "3 faltas seguidas"; las
/// manuales, su motivo recortado a 30 caracteres.
String motivoCortoBaja(String? tipo, String? motivo) {
  if (tipo == 'automatica_faltas') return '3 faltas seguidas';
  final m = (motivo ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
  if (m.isEmpty) return 'Baja manual';
  return m.length <= _maxMotivoCorto
      ? m
      : '${m.substring(0, _maxMotivoCorto - 1).trimRight()}…';
}

/// Resultado de "Revisar bajas".
String textoBajasRevisadas(int n) => switch (n) {
  0 => 'No hubo guardias para dar de baja.',
  1 => 'Se dio de baja 1 guardia.',
  _ => 'Se dieron de baja $n guardias.',
};

/// Del día 1 del mes de hoy hasta hoy (Honduras).
({String desde, String hasta}) mesEnCurso([DateTime? ahora]) {
  final hoy = hoyHonduras(ahora);
  return (desde: '${hoy.substring(0, 8)}01', hasta: hoy);
}

// ---------- Modelos ----------

class Baja {
  final String bajaId;
  final String guardiaId;
  final String codigoCarnet;
  final String nombre;
  final String? puestoId;
  final String puestoNombre;
  final String? regionId;
  final String regionNombre;
  final String fecha;
  final String tipo;
  final String? motivo;
  final List<String> diasFaltados;
  final bool reactivada;

  const Baja({
    required this.bajaId,
    required this.guardiaId,
    required this.codigoCarnet,
    required this.nombre,
    this.puestoId,
    required this.puestoNombre,
    this.regionId,
    required this.regionNombre,
    required this.fecha,
    required this.tipo,
    this.motivo,
    this.diasFaltados = const [],
    this.reactivada = false,
  });

  factory Baja.desdeFila(Map<String, dynamic> f) => Baja(
    bajaId: '${f['baja_id']}',
    guardiaId: '${f['guardia_id']}',
    codigoCarnet: '${f['codigo_carnet'] ?? ''}',
    nombre: '${f['nombre_completo'] ?? '(nombre no disponible)'}',
    puestoId: _textoONulo(f['puesto_id']),
    puestoNombre: _textoONulo(f['puesto_nombre']) ?? 'Sin puesto',
    regionId: _textoONulo(f['region_id']),
    regionNombre: _textoONulo(f['region_nombre']) ?? 'Sin región',
    fecha: _fecha(f['fecha']),
    tipo: '${f['tipo'] ?? ''}',
    motivo: _textoONulo(f['motivo']),
    diasFaltados: [
      for (final d in (f['dias_faltados'] as List?) ?? const []) _fecha(d),
    ]..sort(),
    reactivada: f['reactivada'] == true,
  );

  bool get automatica => tipo == 'automatica_faltas';
  String get motivoCorto => motivoCortoBaja(tipo, motivo);
}

class ResumenBajasRegion {
  final String? regionId;
  final String regionNombre;
  final int total;
  final int automaticas;
  final int manuales;
  final int reactivadas;

  const ResumenBajasRegion({
    this.regionId,
    required this.regionNombre,
    required this.total,
    required this.automaticas,
    required this.manuales,
    required this.reactivadas,
  });

  factory ResumenBajasRegion.desdeFila(Map<String, dynamic> f) =>
      ResumenBajasRegion(
        regionId: _textoONulo(f['region_id']),
        regionNombre: _textoONulo(f['region_nombre']) ?? 'Sin región',
        total: _entero(f['total']),
        automaticas: _entero(f['automaticas']),
        manuales: _entero(f['manuales']),
        reactivadas: _entero(f['reactivadas']),
      );
}

/// Suma de todas las regiones.
ResumenBajasRegion totalResumenBajas(List<ResumenBajasRegion> l) =>
    ResumenBajasRegion(
      regionNombre: 'Total',
      total: l.fold(0, (s, r) => s + r.total),
      automaticas: l.fold(0, (s, r) => s + r.automaticas),
      manuales: l.fold(0, (s, r) => s + r.manuales),
      reactivadas: l.fold(0, (s, r) => s + r.reactivadas),
    );

/// Filtro por tipo (null = todos). La más reciente arriba.
List<Baja> filtrarBajas(List<Baja> l, {String? tipo}) =>
    [
      for (final b in l)
        if (tipo == null || b.tipo == tipo) b,
    ]..sort((a, b) {
      final c = b.fecha.compareTo(a.fecha);
      return c != 0 ? c : a.nombre.compareTo(b.nombre);
    });

// ---------- Servicio ----------

class BajasService {
  const BajasService();

  Future<List<Baja>> listar({
    String? desde,
    String? hasta,
    String? regionId,
  }) async {
    final filas = await supabase.rpc(
      'bajas_listar',
      params: {'p_desde': ?desde, 'p_hasta': ?hasta, 'p_region_id': ?regionId},
    );
    return [
      for (final f in filas as List)
        Baja.desdeFila(Map<String, dynamic>.from(f as Map)),
    ];
  }

  Future<List<ResumenBajasRegion>> resumen({
    String? desde,
    String? hasta,
  }) async {
    final filas = await supabase.rpc(
      'bajas_resumen',
      params: {'p_desde': ?desde, 'p_hasta': ?hasta},
    );
    return [
      for (final f in filas as List)
        ResumenBajasRegion.desdeFila(Map<String, dynamic>.from(f as Map)),
    ]..sort((a, b) => a.regionNombre.compareTo(b.regionNombre));
  }

  Future<int> revisar() async {
    final n = await supabase.rpc('revisar_bajas_automaticas');
    return n is num ? n.toInt() : int.tryParse('$n') ?? 0;
  }

  Future<void> reactivar(String guardiaId, String motivo) async {
    await supabase.rpc(
      'reactivar_guardia',
      params: {'p_guardia_id': guardiaId, 'p_motivo': motivo.trim()},
    );
  }
}

int _entero(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

String _fecha(Object? v) {
  final s = '${v ?? ''}';
  return s.length >= 10 ? s.substring(0, 10) : s;
}

String? _textoONulo(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

// ---------- Exportar ----------

const encabezadosExcelBajas = [
  'Guardia',
  'Carnet',
  'Puesto',
  'Región',
  'Fecha de baja',
  'Tipo',
  'Motivo',
  'Días faltados',
  'Reactivada',
];

/// Filas del Excel de bajas (mismo orden que la pantalla).
List<List<Object?>> filasExcelBajas(List<Baja> l) => [
  for (final b in l)
    [
      b.nombre,
      b.codigoCarnet,
      b.puestoNombre,
      b.regionNombre,
      fechaCorta(b.fecha),
      nombreTipoBaja(b.tipo),
      b.motivo ?? b.motivoCorto,
      b.diasFaltados.map(fechaCorta).join(', '),
      b.reactivada ? 'Sí' : 'No',
    ],
];
