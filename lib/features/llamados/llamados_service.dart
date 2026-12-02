// lib/features/llamados/llamados_service.dart
// Llamados de atención (migración 006).
// - registrar_llamado: solo rrhh y jefe_operaciones. Devuelve 'verbal' o
//   'escrito'. Con p_asistencia_id de una tardanza pendiente, la resuelve sin
//   descuento.
// - llamados_resumen y la tabla llamados_atencion: rrhh, gerencia y
//   jefe_operaciones (gerencia solo lectura).
// Regla del servidor: 3 verbales en 180 días; del cuarto en adelante,
// escritos. La app solo muestra; el servidor decide el tipo.
import '../../core/fecha_honduras.dart';
import '../../core/supabase.dart';
import '../rrhh/rrhh_service.dart' show ConAvisos;

/// Verbales permitidos en la ventana de 180 días.
const maxVerbales = 3;
const diasVentanaLlamados = 180;

/// Tardanzas de menos de estos minutos no descuentan: solo llamado.
const minutosMinimoDescuento = 30;

/// Roles que pueden registrar llamados.
bool puedeRegistrarLlamado(String rol) =>
    rol == 'rrhh' || rol == 'jefe_operaciones';

/// Roles que pueden ver llamados (historial y resumen).
bool puedeVerLlamados(String rol) =>
    puedeRegistrarLlamado(rol) || rol == 'gerencia';

// ---------- Tardanza: qué botones mostrar ----------

/// Qué acciones ofrece la hoja de una tardanza según sus minutos.
/// - Menos de 30: solo "Registrar llamado de atención" (sin Compensada ni
///   No compensada).
/// - 30 o más: Compensada / No compensada y, opcional, el llamado.
({bool resolver, bool llamado, bool soloLlamado}) accionesTardanza(
  int minutosTarde,
) {
  final resolver = minutosTarde >= minutosMinimoDescuento;
  return (resolver: resolver, llamado: true, soloLlamado: !resolver);
}

// ---------- Modelos y textos ----------

class Llamado {
  final String id;
  final String guardiaId;
  final String tipo; // verbal | escrito
  final String motivo;
  final String fecha; // yyyy-MM-dd
  final String? asistenciaId;
  final DateTime? creadoEn; // UTC

  const Llamado({
    required this.id,
    required this.guardiaId,
    required this.tipo,
    required this.motivo,
    required this.fecha,
    required this.asistenciaId,
    required this.creadoEn,
  });

  factory Llamado.desdeFila(Map<String, dynamic> f) => Llamado(
    id: '${f['id']}',
    guardiaId: '${f['guardia_id']}',
    tipo: '${f['tipo']}',
    motivo: '${f['motivo'] ?? ''}',
    fecha: '${f['fecha'] ?? ''}',
    asistenciaId: f['asistencia_id']?.toString(),
    creadoEn: f['creado_en'] == null
        ? null
        : DateTime.tryParse('${f['creado_en']}')?.toUtc(),
  );

  bool get escrito => tipo == 'escrito';
}

class ResumenLlamados {
  final int verbalesVigentes;
  final int escritos;
  final String proximoTipo; // verbal | escrito

  const ResumenLlamados({
    required this.verbalesVigentes,
    required this.escritos,
    required this.proximoTipo,
  });

  factory ResumenLlamados.desdeFila(Map<String, dynamic> f) => ResumenLlamados(
    verbalesVigentes: _entero(f['verbales_vigentes']),
    escritos: _entero(f['escritos']),
    proximoTipo: '${f['proximo_tipo'] ?? ''}',
  );
}

/// "Verbal" / "Escrito".
String nombreTipoLlamado(String tipo) => switch (tipo) {
  'verbal' => 'Verbal',
  'escrito' => 'Escrito',
  _ => tipo,
};

/// "Verbales: X de 3".
String textoVerbales(int verbales) => 'Verbales: $verbales de $maxVerbales';

/// "Verbales: 2 de 3 · El próximo será: verbal".
String textoResumenLlamados(ResumenLlamados r) =>
    '${textoVerbales(r.verbalesVigentes)} · '
    'El próximo será: ${r.proximoTipo}';

/// Mensaje después de registrar un llamado.
String mensajeLlamadoRegistrado(String tipo) => tipo == 'escrito'
    ? 'Se registró un llamado ESCRITO. Debe entregarse por escrito al guardia'
    : 'Se registró un llamado VERBAL';

/// Más recientes arriba (fecha y luego hora de registro).
List<Llamado> ordenarLlamados(List<Llamado> lista) => [...lista]
  ..sort((a, b) {
    final f = b.fecha.compareTo(a.fecha);
    if (f != 0) return f;
    final ca = a.creadoEn, cb = b.creadoEn;
    return ca == null || cb == null ? 0 : cb.compareTo(ca);
  });

// ---------- Servicio ----------

class LlamadoConGuardia {
  final Llamado llamado;
  final String guardia;
  const LlamadoConGuardia(this.llamado, this.guardia);
}

class LlamadosService {
  const LlamadosService();

  static const _columnas =
      'id, guardia_id, tipo, motivo, fecha, asistencia_id, creado_en';

  Future<ResumenLlamados> resumen(String guardiaId) async {
    final r = await supabase.rpc(
      'llamados_resumen',
      params: {'p_guardia_id': guardiaId},
    );
    final fila = r is List ? (r.isEmpty ? null : r.first) : r;
    if (fila is! Map) {
      return const ResumenLlamados(
        verbalesVigentes: 0,
        escritos: 0,
        proximoTipo: 'verbal',
      );
    }
    return ResumenLlamados.desdeFila(Map<String, dynamic>.from(fila));
  }

  Future<List<Llamado>> historial(String guardiaId) async {
    final filas = await supabase
        .from('llamados_atencion')
        .select(_columnas)
        .eq('guardia_id', guardiaId)
        .order('fecha', ascending: false)
        .order('creado_en', ascending: false);
    return ordenarLlamados([for (final f in filas) Llamado.desdeFila(f)]);
  }

  /// Llamados de los últimos 180 días con el nombre del guardia.
  Future<ConAvisos<List<LlamadoConGuardia>>> recientes() async {
    final desde = sumarDias(hoyHonduras(), -diasVentanaLlamados);
    final filas = await supabase
        .from('llamados_atencion')
        .select(_columnas)
        .gte('fecha', desde)
        .order('fecha', ascending: false)
        .order('creado_en', ascending: false)
        .limit(1000);
    final llamados = ordenarLlamados([
      for (final f in filas) Llamado.desdeFila(f),
    ]);
    final ids = {for (final l in llamados) l.guardiaId}.toList();
    final avisos = <String>[];
    final nombres = <String, String>{};
    if (ids.isNotEmpty) {
      final gs = await supabase
          .from('guardias')
          .select('id, nombre_completo')
          .inFilter('id', ids);
      for (final g in gs) {
        nombres['${g['id']}'] = '${g['nombre_completo'] ?? ''}';
      }
      final faltan = ids.where((id) => !nombres.containsKey(id)).length;
      if (faltan > 0) {
        avisos.add(
          'El servidor no devolvió el nombre de $faltan guardia(s) '
          '(tabla "guardias"). Puede faltar un permiso de lectura (RLS).',
        );
      }
    }
    return ConAvisos([
      for (final l in llamados)
        LlamadoConGuardia(l, nombres[l.guardiaId] ?? '(nombre no disponible)'),
    ], avisos);
  }

  /// Devuelve el tipo registrado: 'verbal' o 'escrito'.
  Future<String> registrar({
    required String guardiaId,
    required String motivo,
    String? asistenciaId,
  }) async {
    final tipo = await supabase.rpc(
      'registrar_llamado',
      params: {
        'p_guardia_id': guardiaId,
        'p_motivo': motivo.trim(),
        'p_asistencia_id': ?asistenciaId,
      },
    );
    return '$tipo';
  }
}

int _entero(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
