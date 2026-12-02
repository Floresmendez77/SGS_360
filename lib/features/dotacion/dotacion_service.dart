// lib/features/dotacion/dotacion_service.dart
// Dotación por puesto y faltistas del día (migración 005).
// RPC: dotacion_del_dia, faltistas_del_dia y fijar_dotacion.
// Pueden leer: monitoreo, jefe_operaciones, rrhh, gerencia y jefe_regional
// (este último solo su región; lo filtra el servidor). Fijar la dotación:
// monitoreo, jefe_operaciones y rrhh (la app solo lo ofrece a los dos
// primeros). La fecha siempre se calcula con fecha_honduras.dart.
import '../../core/fecha_honduras.dart';
import '../../core/supabase.dart';
import '../rrhh/rrhh_service.dart' show textoHoraLlegada;
import '../supervisor/lista_service.dart' show numeroCupo;

/// Días hacia atrás que se pueden consultar.
const maxDiasDotacion = 45;

/// Rango permitido para la dotación de un puesto.
const minDotacion = 0;
const maxDotacion = 500;

/// "1 justificado" / "N justificados".
String textoJustificados(int n) => n == 1 ? '1 justificado' : '$n justificados';

/// Total de justificados del día.
int totalJustificados(List<DotacionPuesto> puestos) =>
    puestos.fold(0, (s, p) => s + p.justificados);

/// Roles a los que la app ofrece "Fijar dotación".
bool puedeFijarDotacion(String rol) =>
    rol == 'monitoreo' || rol == 'jefe_operaciones';

// ---------- Modelos ----------

class DotacionPuesto {
  final String puestoId;
  final String puestoNombre;
  final String? regionId;
  final int dotacionRequerida;
  final int programados;
  final int presentes;
  final int tardaron;
  final int ausentes;
  final int sinVerificar;
  final bool faltaDotacion;

  /// Con ausencia justificada (migración 010). No cuentan como ausentes ni
  /// como sin verificar.
  final int justificados;

  const DotacionPuesto({
    required this.puestoId,
    required this.puestoNombre,
    required this.regionId,
    required this.dotacionRequerida,
    required this.programados,
    required this.presentes,
    required this.tardaron,
    required this.ausentes,
    required this.sinVerificar,
    required this.faltaDotacion,
    this.justificados = 0,
  });

  factory DotacionPuesto.desdeFila(Map<String, dynamic> f) => DotacionPuesto(
    puestoId: '${f['puesto_id']}',
    puestoNombre: '${f['puesto_nombre'] ?? 'Puesto sin nombre'}',
    regionId: f['region_id']?.toString(),
    dotacionRequerida: _entero(f['dotacion_requerida']),
    programados: _entero(f['programados']),
    presentes: _entero(f['presentes']),
    tardaron: _entero(f['tardaron']),
    ausentes: _entero(f['ausentes']),
    sinVerificar: _entero(f['sin_verificar']),
    faltaDotacion: f['falta_dotacion'] == true,
    justificados: _entero(f['justificados']),
  );

  /// Cuántos guardias faltan para cubrir la dotación (0 si está cubierta).
  int get faltan {
    final d = dotacionRequerida - presentes;
    return d > 0 ? d : 0;
  }
}

class Faltista {
  final String guardiaId;
  final String codigoCarnet;
  final String nombreCompleto;
  final String puestoId;
  final String puestoNombre;
  final String? regionId;
  final String horaEntrada; // "HH:mm:ss"
  final String horaSalida;
  final String situacion; // no_asistio | sin_verificar
  final String? motivo;
  final String? asistenciaId;

  const Faltista({
    required this.guardiaId,
    required this.codigoCarnet,
    required this.nombreCompleto,
    required this.puestoId,
    required this.puestoNombre,
    required this.regionId,
    required this.horaEntrada,
    required this.horaSalida,
    required this.situacion,
    required this.motivo,
    required this.asistenciaId,
  });

  factory Faltista.desdeFila(Map<String, dynamic> f) => Faltista(
    guardiaId: '${f['guardia_id']}',
    codigoCarnet: '${f['codigo_carnet'] ?? ''}',
    nombreCompleto: '${f['nombre_completo'] ?? '(nombre no disponible)'}',
    puestoId: '${f['puesto_id']}',
    puestoNombre: '${f['puesto_nombre'] ?? 'Puesto sin nombre'}',
    regionId: f['region_id']?.toString(),
    horaEntrada: '${f['hora_entrada'] ?? ''}',
    horaSalida: '${f['hora_salida'] ?? ''}',
    situacion: '${f['situacion']}',
    motivo: _textoONulo(f['motivo']),
    asistenciaId: _textoONulo(f['asistencia_id']),
  );

  bool get noAsistio => situacion == 'no_asistio';
  bool get sinVerificar => situacion == 'sin_verificar';

  String get turno => textoTurno(horaEntrada, horaSalida);
}

/// Una fila de cupos_del_dia (migración 006).
class CupoDelDia {
  final String puestoId;
  final String puestoNombre;
  final int cupo;
  final String guardiaId;
  final String codigoCarnet;
  final String nombreCompleto;
  final String estado; // asistio | tardo
  final int minutosTarde;
  final String? horaLlegada; // "HH:mm" en hora de Honduras

  const CupoDelDia({
    required this.puestoId,
    required this.puestoNombre,
    required this.cupo,
    required this.guardiaId,
    required this.codigoCarnet,
    required this.nombreCompleto,
    required this.estado,
    required this.minutosTarde,
    required this.horaLlegada,
  });

  factory CupoDelDia.desdeFila(Map<String, dynamic> f) => CupoDelDia(
    puestoId: '${f['puesto_id']}',
    puestoNombre: '${f['puesto_nombre'] ?? 'Puesto sin nombre'}',
    cupo: _entero(f['cupo']),
    guardiaId: '${f['guardia_id']}',
    codigoCarnet: '${f['codigo_carnet'] ?? ''}',
    nombreCompleto: '${f['nombre_completo'] ?? '(nombre no disponible)'}',
    estado: '${f['estado'] ?? ''}',
    minutosTarde: _entero(f['minutos_tarde']),
    horaLlegada: textoHoraLlegada(f['hora_llegada']),
  );

  String get estadoTexto => switch (estado) {
    'asistio' => 'Presente',
    'tardo' => 'Tardó ($minutosTarde min)',
    'no_asistio' => 'Ausente',
    _ => estado,
  };

  /// "001 · Nombre · estado · hora de llegada".
  String get texto =>
      '${numeroCupo(cupo)} · $nombreCompleto · $estadoTexto · '
      '${horaLlegada ?? 'sin hora'}';
}

/// Por número de cupo (y por nombre si se repite).
List<CupoDelDia> ordenarCupos(List<CupoDelDia> cupos) =>
    [...cupos]..sort((a, b) {
      final c = a.cupo.compareTo(b.cupo);
      return c != 0 ? c : _comparaTexto(a.nombreCompleto, b.nombreCompleto);
    });

// ---------- Textos ----------

/// "X de Y".
String textoXdeY(int x, int y) => '$x de $y';

/// "presentes / dotación" para la fila del puesto.
String textoPresentesDotacion(int presentes, int dotacion) =>
    '$presentes / $dotacion';

/// Mismo texto que pone el servidor en las alertas 'dotacion_baja'.
String mensajeDotacionIncompleta(int presentes, int dotacion) =>
    'Dotación incompleta: hay ${textoXdeY(presentes, dotacion)} '
    'guardias requeridos';

/// "HH:mm a HH:mm".
String textoTurno(String entrada, String salida) =>
    '${horaCorta(entrada)} a ${horaCorta(salida)}';

// ---------- Orden y agrupado ----------

/// Puestos con falta de dotación arriba; dentro de cada grupo, los que más
/// guardias necesitan primero y luego por nombre (sin importar mayúsculas).
List<DotacionPuesto> ordenarDotacion(List<DotacionPuesto> puestos) =>
    [...puestos]..sort((a, b) {
      if (a.faltaDotacion != b.faltaDotacion) return a.faltaDotacion ? -1 : 1;
      final f = b.faltan.compareTo(a.faltan);
      if (f != 0) return f;
      return _comparaTexto(a.puestoNombre, b.puestoNombre);
    });

/// Faltistas separados por situación. Cada grupo queda ordenado por puesto,
/// hora de entrada y nombre. Situaciones desconocidas se ignoran.
({List<Faltista> noAsistio, List<Faltista> sinVerificar}) agruparFaltistas(
  List<Faltista> faltistas,
) {
  int orden(Faltista a, Faltista b) {
    final p = _comparaTexto(a.puestoNombre, b.puestoNombre);
    if (p != 0) return p;
    final h = minutosDelDia(a.horaEntrada)
        .compareTo(minutosDelDia(b.horaEntrada));
    if (h != 0) return h;
    return _comparaTexto(a.nombreCompleto, b.nombreCompleto);
  }

  return (
    noAsistio: faltistas.where((f) => f.noAsistio).toList()..sort(orden),
    sinVerificar: faltistas.where((f) => f.sinVerificar).toList()..sort(orden),
  );
}

/// Resumen para Gerencia: puestos con dotación completa e incompleta.
({int completas, int incompletas}) resumenDotacion(
  List<DotacionPuesto> puestos,
) {
  final incompletas = puestos.where((p) => p.faltaDotacion).length;
  return (completas: puestos.length - incompletas, incompletas: incompletas);
}

// ---------- Validaciones de ayuda (el servidor vuelve a validar) ----------

/// Dotación entera entre 0 y 500.
String? validarDotacion(String texto) {
  final t = texto.trim();
  if (t.isEmpty) return 'Escribe la dotación.';
  final n = int.tryParse(t);
  if (n == null) return 'Escribe un número entero.';
  if (n < minDotacion || n > maxDotacion) {
    return 'Debe estar entre $minDotacion y $maxDotacion.';
  }
  return null;
}

/// Fecha "yyyy-MM-dd" no futura y como máximo 45 días atrás.
String? validarFechaDotacion(String fecha, String hoy) {
  if (fecha.compareTo(hoy) > 0) return 'La fecha no puede ser futura.';
  if (fecha.compareTo(sumarDias(hoy, -maxDiasDotacion)) < 0) {
    return 'Máximo $maxDiasDotacion días atrás.';
  }
  return null;
}

// ---------- Servicio ----------

class DotacionService {
  const DotacionService();

  Future<List<DotacionPuesto>> dotacionDelDia(String fecha) async {
    final filas = await supabase.rpc(
      'dotacion_del_dia',
      params: {'p_fecha': fecha},
    );
    return ordenarDotacion([
      for (final f in filas as List) DotacionPuesto.desdeFila(_mapa(f)),
    ]);
  }

  Future<List<Faltista>> faltistasDelDia(String fecha) async {
    final filas = await supabase.rpc(
      'faltistas_del_dia',
      params: {'p_fecha': fecha},
    );
    return [for (final f in filas as List) Faltista.desdeFila(_mapa(f))];
  }

  Future<List<CupoDelDia>> cuposDelDia(String fecha, {String? puestoId}) async {
    final filas = await supabase.rpc(
      'cupos_del_dia',
      params: {'p_fecha': fecha, 'p_puesto_id': ?puestoId},
    );
    return ordenarCupos([
      for (final f in filas as List) CupoDelDia.desdeFila(_mapa(f)),
    ]);
  }

  Future<void> fijarDotacion({
    required String puestoId,
    required int dotacion,
  }) => supabase.rpc(
    'fijar_dotacion',
    params: {'p_puesto_id': puestoId, 'p_dotacion': dotacion},
  );
}

// ---------- Ayudas ----------

int _entero(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

String? _textoONulo(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

Map<String, dynamic> _mapa(Object? f) => Map<String, dynamic>.from(f as Map);

int _comparaTexto(String a, String b) =>
    a.toLowerCase().compareTo(b.toLowerCase());
