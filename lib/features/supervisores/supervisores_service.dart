// lib/features/supervisores/supervisores_service.dart
// Puntualidad y cumplimiento de supervisores (migración 007). Servicio
// reutilizable: lo usan Monitoreo, RRHH y Gerencia, y queda listo para el
// panel del jefe regional (el servidor ya limita su región).
// - llegadas_supervisores(p_desde, p_hasta): una fila por parada (máx. 62
//   días de rango).
// - puntualidad_supervisores(p_desde, p_hasta): una fila por supervisor.
// - programar_ruta(...): monitoreo, jefe_operaciones y jefe_regional; fecha
//   de hoy hasta 30 días adelante.
// La hora real de llegada es la del primer escaneo del QR (la mide el
// servidor). Las fechas de hoy salen de fecha_honduras.dart.
import '../../core/fecha_honduras.dart';
import '../../core/supabase.dart';
import '../rrhh/rrhh_service.dart' show textoHoraLlegada;

/// Rango máximo que acepta el servidor.
const maxDiasRangoSupervisores = 62;

/// Días hacia atrás que se pueden consultar en la lista del día.
const maxDiasAtrasLlegadas = 45;

/// Días hacia adelante para programar una ruta.
const maxDiasProgramarRuta = 30;

// ---------- Situación de una parada ----------

/// Tono del chip; la pantalla lo traduce a los colores del tema.
enum TonoSituacion { verde, naranja, rojo, gris }

/// "Tarde X min".
String textoTarde(int minutos) => 'Tarde $minutos min';

/// Texto y tono del chip según la situación que devuelve el servidor.
({String texto, TonoSituacion tono}) chipSituacion(
  String situacion,
  int? minutosTarde,
) => switch (situacion) {
  'a_tiempo' => (texto: 'A tiempo', tono: TonoSituacion.verde),
  'tarde' => (
    texto: textoTarde(minutosTarde ?? 0),
    tono: TonoSituacion.naranja,
  ),
  'sin_visita' => (texto: 'Sin visita', tono: TonoSituacion.rojo),
  'pendiente' => (texto: 'Pendiente', tono: TonoSituacion.gris),
  _ => (texto: situacion, tono: TonoSituacion.gris),
};

// ---------- Modelos ----------

class LlegadaSupervisor {
  final String fecha; // yyyy-MM-dd
  final String supervisorId;
  final String codigoEmpleado;
  final String supervisorNombre;
  final String? regionId;
  final String puestoId;
  final String puestoNombre;
  final String? horaEsperada; // "HH:mm"
  final String? horaLlegada; // "HH:mm" en hora de Honduras
  final int? minutosTarde;
  final String situacion; // a_tiempo | tarde | sin_visita | pendiente
  final String? visitaId;
  final String? visitaEstado;

  const LlegadaSupervisor({
    required this.fecha,
    required this.supervisorId,
    required this.codigoEmpleado,
    required this.supervisorNombre,
    required this.regionId,
    required this.puestoId,
    required this.puestoNombre,
    required this.horaEsperada,
    required this.horaLlegada,
    required this.minutosTarde,
    required this.situacion,
    required this.visitaId,
    required this.visitaEstado,
  });

  factory LlegadaSupervisor.desdeFila(Map<String, dynamic> f) =>
      LlegadaSupervisor(
        fecha: '${f['fecha'] ?? ''}',
        supervisorId: '${f['supervisor_id']}',
        codigoEmpleado: '${f['codigo_empleado'] ?? ''}',
        supervisorNombre:
            '${f['supervisor_nombre'] ?? '(nombre no disponible)'}',
        regionId: f['region_id']?.toString(),
        puestoId: '${f['puesto_id']}',
        puestoNombre: '${f['puesto_nombre'] ?? 'Puesto sin nombre'}',
        horaEsperada: _hora(f['hora_esperada']),
        horaLlegada: textoHoraLlegada(f['hora_llegada']),
        minutosTarde: _enteroONulo(f['minutos_tarde']),
        situacion: '${f['situacion'] ?? ''}',
        visitaId: _textoONulo(f['visita_id']),
        visitaEstado: _textoONulo(f['visita_estado']),
      );

  ({String texto, TonoSituacion tono}) get chip =>
      chipSituacion(situacion, minutosTarde);
}

class PuntualidadSupervisor {
  final String supervisorId;
  final String codigoEmpleado;
  final String supervisorNombre;
  final String? regionId;
  final int paradas;
  final int aTiempo;
  final int tardes;
  final int sinVisita;
  final int pendientes;
  final int minutosTardeTotal;
  final int visitasCompletas;
  final int visitasIncompletas;
  final double? cumplimientoPct; // 0 a 100, o null

  const PuntualidadSupervisor({
    required this.supervisorId,
    required this.codigoEmpleado,
    required this.supervisorNombre,
    required this.regionId,
    required this.paradas,
    required this.aTiempo,
    required this.tardes,
    required this.sinVisita,
    required this.pendientes,
    required this.minutosTardeTotal,
    required this.visitasCompletas,
    required this.visitasIncompletas,
    required this.cumplimientoPct,
  });

  factory PuntualidadSupervisor.desdeFila(Map<String, dynamic> f) =>
      PuntualidadSupervisor(
        supervisorId: '${f['supervisor_id']}',
        codigoEmpleado: '${f['codigo_empleado'] ?? ''}',
        supervisorNombre:
            '${f['supervisor_nombre'] ?? '(nombre no disponible)'}',
        regionId: f['region_id']?.toString(),
        paradas: _entero(f['paradas']),
        aTiempo: _entero(f['a_tiempo']),
        tardes: _entero(f['tardes']),
        sinVisita: _entero(f['sin_visita']),
        pendientes: _entero(f['pendientes']),
        minutosTardeTotal: _entero(f['minutos_tarde_total']),
        visitasCompletas: _entero(f['visitas_completas']),
        visitasIncompletas: _entero(f['visitas_incompletas']),
        cumplimientoPct: f['cumplimiento_pct'] is num
            ? (f['cumplimiento_pct'] as num).toDouble()
            : double.tryParse('${f['cumplimiento_pct']}'),
      );

  /// "87 %" o "—" si el servidor no lo calculó.
  String get textoCumplimiento => cumplimientoPct == null
      ? '—'
      : '${cumplimientoPct!.toStringAsFixed(cumplimientoPct! % 1 == 0 ? 0 : 1)} %';

  /// Valor 0..1 para la barra (0 si no hay porcentaje).
  double get fraccion => ((cumplimientoPct ?? 0) / 100).clamp(0, 1).toDouble();
}

class SupervisorOpcion {
  final String id;
  final String nombre;
  final String codigo;
  const SupervisorOpcion(this.id, this.nombre, this.codigo);

  String get etiqueta => codigo.isEmpty ? nombre : '$nombre ($codigo)';
}

// ---------- Orden, conteos y rangos ----------

/// De menor a mayor cumplimiento; los que no tienen porcentaje al final;
/// a igual porcentaje, por nombre.
List<PuntualidadSupervisor> ordenarPorCumplimiento(
  List<PuntualidadSupervisor> lista,
) => [...lista]
  ..sort((a, b) {
    final pa = a.cumplimientoPct, pb = b.cumplimientoPct;
    if (pa == null && pb != null) return 1;
    if (pa != null && pb == null) return -1;
    if (pa != null && pb != null) {
      final c = pa.compareTo(pb);
      if (c != 0) return c;
    }
    return a.supervisorNombre.toLowerCase().compareTo(
      b.supervisorNombre.toLowerCase(),
    );
  });

/// Paradas del día: por hora esperada (sin hora al final), luego
/// supervisor y puesto.
List<LlegadaSupervisor> ordenarLlegadas(List<LlegadaSupervisor> lista) =>
    [...lista]..sort((a, b) {
      final f = a.fecha.compareTo(b.fecha);
      if (f != 0) return f;
      final ha = a.horaEsperada, hb = b.horaEsperada;
      if (ha == null && hb != null) return 1;
      if (ha != null && hb == null) return -1;
      if (ha != null && hb != null) {
        final c = ha.compareTo(hb);
        if (c != 0) return c;
      }
      final s = a.supervisorNombre.toLowerCase().compareTo(
        b.supervisorNombre.toLowerCase(),
      );
      if (s != 0) return s;
      return a.puestoNombre.toLowerCase().compareTo(
        b.puestoNombre.toLowerCase(),
      );
    });

/// Contadores por situación.
({int aTiempo, int tarde, int sinVisita, int pendientes}) contarSituaciones(
  List<LlegadaSupervisor> lista,
) {
  int n(String s) => lista.where((l) => l.situacion == s).length;
  return (
    aTiempo: n('a_tiempo'),
    tarde: n('tarde'),
    sinVisita: n('sin_visita'),
    pendientes: n('pendiente'),
  );
}

/// Mes actual: del día 1 hasta hoy (no incluye días futuros, que solo
/// tendrían paradas pendientes). `hoy` en formato yyyy-MM-dd.
({String desde, String hasta}) rangoMesActual(String hoy) =>
    (desde: '${hoy.substring(0, 8)}01', hasta: hoy);

/// Días del rango contando ambos extremos.
int diasDelRango(String desde, String hasta) =>
    DateTime.parse(hasta).difference(DateTime.parse(desde)).inDays + 1;

/// Rango válido: desde <= hasta y máximo 62 días.
String? validarRango(String desde, String hasta) {
  if (desde.compareTo(hasta) > 0) {
    return 'La fecha inicial no puede ser mayor que la final.';
  }
  if (diasDelRango(desde, hasta) > maxDiasRangoSupervisores) {
    return 'El rango puede ser de máximo $maxDiasRangoSupervisores días.';
  }
  return null;
}

/// Fecha para programar ruta: de hoy hasta 30 días adelante.
String? validarFechaRuta(String fecha, String hoy) {
  if (fecha.compareTo(hoy) < 0) return 'La fecha no puede ser pasada.';
  if (fecha.compareTo(sumarDias(hoy, maxDiasProgramarRuta)) > 0) {
    return 'Máximo $maxDiasProgramarRuta días adelante.';
  }
  return null;
}

/// Orden de la parada: entero de 1 en adelante.
String? validarOrden(String texto) {
  final n = int.tryParse(texto.trim());
  return n == null || n < 1
      ? 'Escribe un número entero de 1 en adelante.'
      : null;
}

/// "HH:mm" → "HH:mm:00" para un parámetro time.
String horaParaServidor(String hhmm) => '${horaCorta(hhmm)}:00';

// ---------- Servicio ----------

class SupervisoresService {
  const SupervisoresService();

  Future<List<LlegadaSupervisor>> llegadas({
    required String desde,
    required String hasta,
  }) async {
    final filas = await supabase.rpc(
      'llegadas_supervisores',
      params: {'p_desde': desde, 'p_hasta': hasta},
    );
    return ordenarLlegadas([
      for (final f in filas as List) LlegadaSupervisor.desdeFila(_mapa(f)),
    ]);
  }

  Future<List<PuntualidadSupervisor>> puntualidad({
    required String desde,
    required String hasta,
  }) async {
    final filas = await supabase.rpc(
      'puntualidad_supervisores',
      params: {'p_desde': desde, 'p_hasta': hasta},
    );
    return ordenarPorCumplimiento([
      for (final f in filas as List) PuntualidadSupervisor.desdeFila(_mapa(f)),
    ]);
  }

  /// Crea o actualiza una parada. Devuelve el id de la parada.
  Future<String> programarRuta({
    required String supervisorId,
    required String fecha,
    required String puestoId,
    int orden = 1,
    String? horaEsperada, // "HH:mm"
  }) async {
    final id = await supabase.rpc(
      'programar_ruta',
      params: {
        'p_supervisor_id': supervisorId,
        'p_fecha': fecha,
        'p_puesto_id': puestoId,
        'p_orden': orden,
        'p_hora_esperada': ?(horaEsperada == null
            ? null
            : horaParaServidor(horaEsperada)),
      },
    );
    return '$id';
  }

  /// Supervisores activos que el servidor deja ver (RLS decide).
  Future<List<SupervisorOpcion>> supervisoresActivos() async {
    final filas = await supabase
        .from('usuarios')
        .select('id, nombre_completo, codigo_empleado')
        .eq('rol', 'supervisor')
        .eq('activo', true)
        .order('nombre_completo', ascending: true);
    return [
      for (final f in filas)
        SupervisorOpcion(
          '${f['id']}',
          '${f['nombre_completo'] ?? ''}',
          '${f['codigo_empleado'] ?? ''}',
        ),
    ];
  }
}

// ---------- Ayudas ----------

int _entero(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

int? _enteroONulo(Object? v) =>
    v == null ? null : (v is num ? v.toInt() : int.tryParse('$v'));

String? _textoONulo(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

String? _hora(Object? v) {
  final s = _textoONulo(v);
  return s == null ? null : horaCorta(s);
}

Map<String, dynamic> _mapa(Object? f) => Map<String, dynamic>.from(f as Map);
