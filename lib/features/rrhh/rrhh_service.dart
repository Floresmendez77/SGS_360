// lib/features/rrhh/rrhh_service.dart
// Datos del panel de RRHH: tardanzas, asistencias, reincidencia y las RPC de
// corrección. Las reglas las valida el servidor; la app solo ayuda (motivo
// mínimo, minutos > 0, fecha máxima 45 días atrás) y muestra sus errores
// tal cual. Si el servidor no devuelve nombres (p. ej. por RLS), se avisa.
import '../../core/fecha_honduras.dart';
import '../../core/supabase.dart';
import '../monitoreo/monitoreo_service.dart' show ConAvisos;

export '../monitoreo/monitoreo_service.dart' show ConAvisos;

const minLetrasMotivo = 5;
const maxDiasFaltaManual = 45;
const diasResueltasVisibles = 15;
const limiteFilas = 1000;

// ---------- Validaciones de ayuda (el servidor vuelve a validar) ----------

/// Motivo obligatorio de al menos 5 letras (sin contar espacios a los lados).
String? validarMotivo(String motivo) => motivo.trim().length < minLetrasMotivo
    ? 'Escribe el motivo (mínimo $minLetrasMotivo letras).'
    : null;

/// Minutos de tardanza: entero mayor que 0.
String? validarMinutosTarde(String texto) {
  final n = int.tryParse(texto.trim());
  return n == null || n <= 0
      ? 'Escribe los minutos de tardanza (número mayor que 0).'
      : null;
}

/// Fecha de una falta manual: no futura y máximo 45 días atrás.
String? validarFechaFalta(String fecha, String hoy) {
  if (fecha.compareTo(hoy) > 0) return 'La fecha no puede ser futura.';
  if (fecha.compareTo(sumarDias(hoy, -maxDiasFaltaManual)) < 0) {
    return 'Máximo $maxDiasFaltaManual días atrás.';
  }
  return null;
}

/// Compara nombres sin importar mayúsculas ni tildes.
bool coincideNombre(String nombre, String busqueda) {
  final b = _normalizar(busqueda);
  return b.isEmpty || _normalizar(nombre).contains(b);
}

String _normalizar(String s) {
  const con = 'áéíóúüñÁÉÍÓÚÜÑ';
  const sin = 'aeiouunAEIOUUN';
  final buf = StringBuffer();
  for (final c in s.trim().split('')) {
    final i = con.indexOf(c);
    buf.write(i >= 0 ? sin[i] : c);
  }
  return buf.toString().toLowerCase();
}

// ---------- Modelos ----------

String nombreEstadoAsistencia(String estado) => switch (estado) {
  'asistio' => 'Presente',
  'tardo' => 'Tardó',
  'no_asistio' => 'Ausente',
  _ => estado,
};

const estadosAsistencia = ['asistio', 'tardo', 'no_asistio'];

class AsistenciaRrhh {
  final String id;
  final String guardiaId;
  final String guardia;
  final String puesto;
  final String fecha; // yyyy-MM-dd (día de Honduras)
  final String estado; // asistio | tardo | no_asistio
  final String? horaLlegada; // texto ya listo para mostrar (hora Honduras)
  final int minutosTarde;
  final bool sinCarnet;
  final String? fotoRuta;
  final String? motivoAusencia;
  final bool? tardanzaCompensada; // null = pendiente de resolver
  final bool salidaAnticipada;
  final DateTime? creadoEn; // UTC

  const AsistenciaRrhh({
    required this.id,
    required this.guardiaId,
    required this.guardia,
    required this.puesto,
    required this.fecha,
    required this.estado,
    required this.horaLlegada,
    required this.minutosTarde,
    required this.sinCarnet,
    required this.fotoRuta,
    required this.motivoAusencia,
    required this.tardanzaCompensada,
    required this.salidaAnticipada,
    required this.creadoEn,
  });

  bool get esTardanza => estado == 'tardo';
  bool get tardanzaPendiente => esTardanza && tardanzaCompensada == null;

  String get estadoTexto => estado == 'tardo'
      ? 'Tardó ($minutosTarde min)'
      : nombreEstadoAsistencia(estado);

  String get resultadoTardanza => switch (tardanzaCompensada) {
    null => 'Pendiente',
    true => 'Compensada',
    false => 'No compensada',
  };
}

/// Pendientes primero; dentro de cada grupo, la fecha más reciente arriba
/// (y a igual fecha, la registrada más tarde).
List<AsistenciaRrhh> ordenarTardanzas(List<AsistenciaRrhh> lista) {
  int comparar(AsistenciaRrhh a, AsistenciaRrhh b) {
    final f = b.fecha.compareTo(a.fecha);
    if (f != 0) return f;
    final ca = a.creadoEn, cb = b.creadoEn;
    return ca == null || cb == null ? 0 : cb.compareTo(ca);
  }

  final pendientes = lista.where((a) => a.tardanzaPendiente).toList()
    ..sort(comparar);
  final resueltas = lista.where((a) => !a.tardanzaPendiente).toList()
    ..sort(comparar);
  return [...pendientes, ...resueltas];
}

// ---------- Reincidencia ----------

class TardanzaHistorial {
  final String fecha; // yyyy-MM-dd
  final int minutos;
  final bool? compensada;

  const TardanzaHistorial({
    required this.fecha,
    required this.minutos,
    required this.compensada,
  });
}

class ResumenReincidencia {
  final int en30;
  final int en90;
  final List<TardanzaHistorial> fechas; // últimos 90 días, recientes arriba

  const ResumenReincidencia({
    required this.en30,
    required this.en90,
    required this.fechas,
  });

  /// 3 o más tardanzas en los últimos 30 días.
  bool get reincidente => en30 >= 3;
}

/// Cuenta tardanzas con fecha dentro de los últimos 30 y 90 días, contando
/// hoy (desde hoy-30 hasta hoy, inclusive). Fechas futuras no cuentan.
ResumenReincidencia resumenReincidencia(
  List<TardanzaHistorial> historial,
  String hoy,
) {
  final desde30 = sumarDias(hoy, -30);
  final desde90 = sumarDias(hoy, -90);
  bool entre(String f, String desde) =>
      f.compareTo(desde) >= 0 && f.compareTo(hoy) <= 0;
  final en90 = historial.where((t) => entre(t.fecha, desde90)).toList()
    ..sort((a, b) => b.fecha.compareTo(a.fecha));
  return ResumenReincidencia(
    en30: en90.where((t) => entre(t.fecha, desde30)).length,
    en90: en90.length,
    fechas: en90,
  );
}

// ---------- Falta manual ----------

class AsignacionVigente {
  final String id;
  final String guardiaId;
  final String puestoId;
  final String guardia;
  final String puesto;
  final String turno;

  const AsignacionVigente({
    required this.id,
    required this.guardiaId,
    required this.puestoId,
    required this.guardia,
    required this.puesto,
    required this.turno,
  });
}

/// Asignación que corresponde a un guardia (y, si se sabe, a su puesto) para
/// dejarla elegida al abrir "Registrar falta manual". Null si no hay.
AsignacionVigente? asignacionDelGuardia(
  List<AsignacionVigente> asignaciones,
  String guardiaId, {
  String? puestoId,
}) {
  final delGuardia = asignaciones.where((a) => a.guardiaId == guardiaId);
  if (puestoId != null) {
    for (final a in delGuardia) {
      if (a.puestoId == puestoId) return a;
    }
  }
  return delGuardia.isEmpty ? null : delGuardia.first;
}

// ---------- Servicio ----------

class RrhhService {
  const RrhhService();

  static const _columnas =
      'id, guardia_id, puesto_id, fecha, estado, hora_llegada, minutos_tarde, '
      'sin_carnet, foto_evidencia_ruta, motivo_ausencia, tardanza_compensada, '
      'salida_anticipada, creado_en';

  /// Tardanzas pendientes (todas) y resueltas de los últimos 15 días.
  Future<ConAvisos<List<AsistenciaRrhh>>> tardanzas() async {
    final hoy = hoyHonduras();
    final pendientes = await supabase
        .from('asistencias')
        .select(_columnas)
        .eq('estado', 'tardo')
        .isFilter('tardanza_compensada', null)
        .order('fecha', ascending: false)
        .limit(limiteFilas);
    final resueltas = await supabase
        .from('asistencias')
        .select(_columnas)
        .eq('estado', 'tardo')
        .not('tardanza_compensada', 'is', null)
        .gte('fecha', sumarDias(hoy, -diasResueltasVisibles))
        .order('fecha', ascending: false)
        .limit(limiteFilas);
    final r = await _armar([...pendientes, ...resueltas]);
    return ConAvisos(ordenarTardanzas(r.datos), r.avisos);
  }

  /// Asistencias con fecha entre `desde` y `hasta` (inclusive).
  Future<ConAvisos<List<AsistenciaRrhh>>> asistencias({
    required String desde,
    required String hasta,
  }) async {
    final filas = await supabase
        .from('asistencias')
        .select(_columnas)
        .gte('fecha', desde)
        .lte('fecha', hasta)
        .order('fecha', ascending: false)
        .order('creado_en', ascending: false)
        .limit(limiteFilas);
    final r = await _armar(filas);
    if (filas.length >= limiteFilas) {
      r.avisos.add(
        'Se muestran solo las primeras $limiteFilas asistencias. '
        'Acorta el rango de fechas para ver todas.',
      );
    }
    return r;
  }

  /// Asistencias de un guardia en el período (ficha del guardia, Paso 17b).
  Future<ConAvisos<List<AsistenciaRrhh>>> asistenciasDeGuardia({
    required String guardiaId,
    required String desde,
    required String hasta,
  }) async {
    final filas = await supabase
        .from('asistencias')
        .select(_columnas)
        .eq('guardia_id', guardiaId)
        .gte('fecha', desde)
        .lte('fecha', hasta)
        .order('fecha', ascending: false)
        .limit(limiteFilas);
    return _armar(filas);
  }

  Future<AsistenciaRrhh> asistencia(String id) async {
    final fila = await supabase
        .from('asistencias')
        .select(_columnas)
        .eq('id', id)
        .single();
    return (await _armar([fila])).datos.first;
  }

  /// Tardanzas del guardia en los últimos 90 días, con el resumen 30/90.
  Future<ResumenReincidencia> reincidencia(String guardiaId) async {
    final hoy = hoyHonduras();
    final filas = await supabase
        .from('asistencias')
        .select('fecha, minutos_tarde, tardanza_compensada')
        .eq('guardia_id', guardiaId)
        .eq('estado', 'tardo')
        .gte('fecha', sumarDias(hoy, -90))
        .lte('fecha', hoy);
    return resumenReincidencia([
      for (final f in filas)
        TardanzaHistorial(
          fecha: '${f['fecha']}',
          minutos: (f['minutos_tarde'] as num?)?.toInt() ?? 0,
          compensada: f['tardanza_compensada'] as bool?,
        ),
    ], hoy);
  }

  /// Asignaciones vigentes en `fecha` con guardia activo, para la falta
  /// manual.
  Future<ConAvisos<List<AsignacionVigente>>> asignacionesVigentes(
    String fecha,
  ) async {
    final filas = await supabase
        .from('asignaciones_guardia')
        .select('id, guardia_id, puesto_id, hora_entrada, hora_salida')
        .lte('fecha_inicio', fecha)
        .or('fecha_fin.is.null,fecha_fin.gte.$fecha');
    final avisos = <String>[];
    final guardias = await _filasPorId(
      tabla: 'guardias',
      columnas: 'id, nombre_completo, activo',
      ids: _ids(filas, 'guardia_id'),
      queEs: 'guardia(s)',
      avisos: avisos,
    );
    final puestos = await _filasPorId(
      tabla: 'puestos',
      columnas: 'id, nombre',
      ids: _ids(filas, 'puesto_id'),
      queEs: 'puesto(s)',
      avisos: avisos,
    );
    final lista = <AsignacionVigente>[];
    for (final f in filas) {
      final g = guardias['${f['guardia_id']}'];
      if (g != null && g['activo'] != true) continue; // inactivos fuera
      lista.add(
        AsignacionVigente(
          id: '${f['id']}',
          guardiaId: '${f['guardia_id']}',
          puestoId: '${f['puesto_id']}',
          guardia: '${g?['nombre_completo'] ?? '(nombre no disponible)'}',
          puesto: '${puestos['${f['puesto_id']}']?['nombre'] ?? '(puesto)'}',
          turno:
              '${horaCorta('${f['hora_entrada'] ?? ''}')} a '
              '${horaCorta('${f['hora_salida'] ?? ''}')}',
        ),
      );
    }
    lista.sort((a, b) => a.guardia.compareTo(b.guardia));
    return ConAvisos(lista, avisos);
  }

  // ---------- RPC ----------

  Future<void> resolverTardanza({
    required String asistenciaId,
    required bool compensada,
    required String motivo,
  }) => supabase.rpc(
    'resolver_tardanza',
    params: {
      'p_asistencia_id': asistenciaId,
      'p_compensada': compensada,
      'p_motivo': motivo.trim(),
    },
  );

  /// `minutosTarde` solo se manda si el estado nuevo es 'tardo'; si no, se
  /// omite y el servidor usa su valor por defecto.
  Future<void> corregirAsistencia({
    required String asistenciaId,
    required String estadoNuevo,
    required String motivo,
    int? minutosTarde,
  }) => supabase.rpc(
    'corregir_asistencia',
    params: {
      'p_asistencia_id': asistenciaId,
      'p_estado_nuevo': estadoNuevo,
      'p_motivo': motivo.trim(),
      if (estadoNuevo == 'tardo') 'p_minutos_tarde': minutosTarde,
    },
  );

  Future<void> marcarSalidaAnticipada({
    required String asistenciaId,
    required bool valor,
    required String motivo,
  }) => supabase.rpc(
    'marcar_salida_anticipada',
    params: {
      'p_asistencia_id': asistenciaId,
      'p_valor': valor,
      'p_motivo': motivo.trim(),
    },
  );

  Future<String> registrarFaltaManual({
    required String asignacionId,
    required String fecha,
    required String motivo,
  }) async {
    final id = await supabase.rpc(
      'registrar_falta_manual',
      params: {
        'p_asignacion_id': asignacionId,
        'p_fecha': fecha,
        'p_motivo': motivo.trim(),
      },
    );
    return '$id';
  }

  // ---------- Ayudas ----------

  Future<ConAvisos<List<AsistenciaRrhh>>> _armar(
    List<Map<String, dynamic>> filas,
  ) async {
    final avisos = <String>[];
    final guardias = await _filasPorId(
      tabla: 'guardias',
      columnas: 'id, nombre_completo',
      ids: _ids(filas, 'guardia_id'),
      queEs: 'guardia(s)',
      avisos: avisos,
    );
    final puestos = await _filasPorId(
      tabla: 'puestos',
      columnas: 'id, nombre',
      ids: _ids(filas, 'puesto_id'),
      queEs: 'puesto(s)',
      avisos: avisos,
    );
    String? texto(Object? v) {
      final s = v?.toString() ?? '';
      return s.isEmpty ? null : s;
    }

    return ConAvisos([
      for (final f in filas)
        AsistenciaRrhh(
          id: '${f['id']}',
          guardiaId: '${f['guardia_id']}',
          guardia:
              '${guardias['${f['guardia_id']}']?['nombre_completo'] ?? '(nombre no disponible)'}',
          puesto:
              '${puestos['${f['puesto_id']}']?['nombre'] ?? '(puesto no disponible)'}',
          fecha: '${f['fecha']}',
          estado: '${f['estado']}',
          horaLlegada: textoHoraLlegada(f['hora_llegada']),
          minutosTarde: (f['minutos_tarde'] as num?)?.toInt() ?? 0,
          sinCarnet: f['sin_carnet'] == true,
          fotoRuta: texto(f['foto_evidencia_ruta']),
          motivoAusencia: texto(f['motivo_ausencia']),
          tardanzaCompensada: f['tardanza_compensada'] as bool?,
          salidaAnticipada: f['salida_anticipada'] == true,
          creadoEn: f['creado_en'] == null
              ? null
              : DateTime.tryParse('${f['creado_en']}')?.toUtc(),
        ),
    ], avisos);
  }

  List<String> _ids(List<Map<String, dynamic>> filas, String columna) => {
    for (final f in filas)
      if (f[columna] != null) '${f[columna]}',
  }.toList();

  Future<Map<String, Map<String, dynamic>>> _filasPorId({
    required String tabla,
    required String columnas,
    required List<String> ids,
    required String queEs,
    required List<String> avisos,
  }) async {
    if (ids.isEmpty) return {};
    final filas = await supabase
        .from(tabla)
        .select(columnas)
        .inFilter('id', ids);
    final mapa = {for (final f in filas) '${f['id']}': f};
    final faltan = ids.where((id) => !mapa.containsKey(id)).length;
    if (faltan > 0) {
      avisos.add(
        'El servidor no devolvió $faltan $queEs (tabla "$tabla"). '
        'Puede faltar un permiso de lectura (RLS) para este rol.',
      );
    }
    return mapa;
  }
}

/// `hora_llegada` puede venir como fecha-hora (timestamptz) o como hora
/// ("HH:mm:ss"). Devuelve "HH:mm" en hora de Honduras, o null.
String? textoHoraLlegada(Object? valor) {
  if (valor == null) return null;
  final s = '$valor';
  if (s.isEmpty) return null;
  if (s.contains('T') || (s.contains(' ') && s.length > 8)) {
    final t = DateTime.tryParse(s);
    if (t != null) return horaHonduras(t);
  }
  return horaCorta(s);
}
