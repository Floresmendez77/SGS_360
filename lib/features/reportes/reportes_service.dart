// lib/features/reportes/reportes_service.dart
// Reportes del jefe regional (migración 009).
// - crear_reporte_jefe(p_puesto_id, p_texto, p_tipo, p_ronda_id): solo
//   jefe_regional. Un 'incidente' crea una alerta 'reporte_jefe'.
// - reportes_jefe_listar(p_desde, p_hasta): máximo 31 días. El jefe ve solo
//   los suyos; monitoreo, jefe_operaciones y gerencia ven todos.
// La tabla reportes_jefe no se lee directamente.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../core/supabase.dart';
import '../guardias/guardias_service.dart' show GuardiasService, Puesto;

const tiposReporte = ['novedad', 'incidente', 'observacion'];

const minCaracteresReporte = 5;
const maxCaracteresReporte = 1000;

/// Días hacia atrás en los selectores de fecha de reportes.
const maxDiasAtrasReportes = 45;

String nombreTipoReporte(String tipo) => switch (tipo) {
  'novedad' => 'Novedad',
  'incidente' => 'Incidente',
  'observacion' => 'Observación',
  _ => tipo,
};

/// Tono del chip de tipo; la pantalla lo traduce a colores del tema.
enum TonoReporte { azul, rojo, gris }

/// Chip de tipo: azul Novedad, rojo Incidente, gris Observación.
({String texto, TonoReporte tono}) chipTipoReporte(String tipo) =>
    switch (tipo) {
      'novedad' => (texto: 'Novedad', tono: TonoReporte.azul),
      'incidente' => (texto: 'Incidente', tono: TonoReporte.rojo),
      'observacion' => (texto: 'Observación', tono: TonoReporte.gris),
      _ => (texto: tipo, tono: TonoReporte.gris),
    };

/// Contador de caracteres del texto (sin espacios al inicio y al final):
/// "12 / 1000". `valido` es false si tiene menos de 5 o más de 1000.
({String texto, bool valido, int largo}) contadorCaracteres(String texto) {
  final n = texto.trim().length;
  return (
    texto: '$n / $maxCaracteresReporte',
    valido: n >= minCaracteresReporte && n <= maxCaracteresReporte,
    largo: n,
  );
}

/// Mensaje de validación del texto, o null si está bien.
String? validarTextoReporte(String texto) {
  final n = texto.trim().length;
  if (n < minCaracteresReporte) {
    return 'Escribe al menos $minCaracteresReporte caracteres.';
  }
  if (n > maxCaracteresReporte) {
    return 'Máximo $maxCaracteresReporte caracteres.';
  }
  return null;
}

class ReporteJefe {
  final String id;
  final String jefeId;
  final String jefeNombre;
  final String? regionId;
  final String puestoId;
  final String puestoNombre;
  final String tipo;
  final String texto;
  final String? rondaId;
  final DateTime? creadoEn; // UTC

  const ReporteJefe({
    required this.id,
    required this.jefeId,
    required this.jefeNombre,
    required this.regionId,
    required this.puestoId,
    required this.puestoNombre,
    required this.tipo,
    required this.texto,
    required this.rondaId,
    required this.creadoEn,
  });

  factory ReporteJefe.desdeFila(Map<String, dynamic> f) => ReporteJefe(
    id: '${f['id']}',
    jefeId: '${f['jefe_id']}',
    jefeNombre: '${f['jefe_nombre'] ?? '(nombre no disponible)'}',
    regionId: _textoONulo(f['region_id']),
    puestoId: '${f['puesto_id']}',
    puestoNombre: '${f['puesto_nombre'] ?? 'Puesto sin nombre'}',
    tipo: '${f['tipo'] ?? ''}',
    texto: '${f['texto'] ?? ''}',
    rondaId: _textoONulo(f['ronda_id']),
    creadoEn: DateTime.tryParse('${f['creado_en']}')?.toUtc(),
  );

  ({String texto, TonoReporte tono}) get chip => chipTipoReporte(tipo);
}

/// Filtro de la lista de Monitoreo: por tipos (vacío = todos) y por jefe
/// (null = todos). Más recientes arriba.
List<ReporteJefe> filtrarReportes(
  List<ReporteJefe> lista, {
  Set<String> tipos = const {},
  String? jefeId,
}) => [
  for (final r in lista)
    if ((tipos.isEmpty || tipos.contains(r.tipo)) &&
        (jefeId == null || r.jefeId == jefeId))
      r,
];

/// Jefes presentes en la lista (id → nombre), ordenados por nombre.
List<({String id, String nombre})> jefesDeReportes(List<ReporteJefe> lista) {
  final m = <String, String>{for (final r in lista) r.jefeId: r.jefeNombre};
  return [for (final e in m.entries) (id: e.key, nombre: e.value)]
    ..sort((a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()));
}

class ReportesService {
  const ReportesService();

  Future<String> crear({
    required String puestoId,
    required String texto,
    required String tipo,
    String? rondaId,
  }) async {
    final id = await supabase.rpc(
      'crear_reporte_jefe',
      params: {
        'p_puesto_id': puestoId,
        'p_texto': texto.trim(),
        'p_tipo': tipo,
        'p_ronda_id': ?rondaId,
      },
    );
    return '$id';
  }

  /// Reportes de un rango (por defecto un solo día), más recientes arriba.
  Future<List<ReporteJefe>> listar({
    required String desde,
    required String hasta,
  }) async {
    final filas = await supabase.rpc(
      'reportes_jefe_listar',
      params: {'p_desde': desde, 'p_hasta': hasta},
    );
    final l = [
      for (final f in filas as List)
        ReporteJefe.desdeFila(Map<String, dynamic>.from(f as Map)),
    ];
    l.sort((a, b) {
      final x = a.creadoEn, y = b.creadoEn;
      if (x == null || y == null) return 0;
      return y.compareTo(x);
    });
    return l;
  }

  /// Puestos activos de la región del jefe. Si la tabla puestos no deja
  /// filtrar por región, se muestran todos los activos y el servidor valida
  /// la región al guardar.
  Future<List<Puesto>> puestosDeRegion(String? regionId) async {
    if (regionId == null) return const GuardiasService().puestosActivos();
    try {
      final filas = await supabase
          .from('puestos')
          .select('id, nombre')
          .eq('region_id', regionId)
          .eq('activo', true)
          .order('nombre', ascending: true);
      return [for (final p in filas) Puesto('${p['id']}', '${p['nombre']}')];
    } on PostgrestException {
      return const GuardiasService().puestosActivos();
    }
  }
}

String? _textoONulo(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}
