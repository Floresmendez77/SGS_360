// lib/features/rondas/rondas_service.dart
// Rondas del jefe regional con QR de control (migración 008).
// - Jefe regional: iniciar_ronda, escanear_punto, terminar_ronda.
// - Monitoreo y jefe_operaciones: programar_ronda, puntos de control
//   (crear_punto_control, desactivar_punto_control, fijar_ronda_minutos y
//   select de puntos_control).
// - Todos los paneles: rondas_del_dia (el servidor limita al jefe regional a
//   las suyas) y ronda_progreso (nunca devuelve el código QR de un punto).
// El servidor decide si la ronda cumplió: la app NO usa el reloj del
// teléfono para eso; solo hace avanzar el contador en pantalla a partir de
// los minutos que devuelve el servidor. Las fechas salen de
// fecha_honduras.dart.
import '../../core/fecha_honduras.dart';
import '../../core/supabase.dart';
import '../supervisores/supervisores_service.dart' show horaParaServidor;

/// Límites de fijar_ronda_minutos.
const minRondaMinutos = 5;
const maxRondaMinutos = 240;

/// Días hacia atrás y hacia adelante en el selector de fecha de Monitoreo.
const maxDiasAtrasRondas = 45;
const maxDiasAdelanteRondas = 30;

// ---------- Textos ----------

/// "3 de 8 puntos" ("1 de 1 punto").
String textoPuntos(int escaneados, int total) =>
    '$escaneados de $total ${total == 1 ? 'punto' : 'puntos'}';

/// Segundos → "mm:ss" (los minutos pueden pasar de 59: "125:03").
String formatoReloj(int segundos) {
  final s = segundos < 0 ? 0 : segundos;
  final m = s ~/ 60;
  final r = s % 60;
  return '${m.toString().padLeft(2, '0')}:${r.toString().padLeft(2, '0')}';
}

/// "18:20 de 30:00 mínimo".
String textoContador(int segundos, int minutosMinimo) =>
    '${formatoReloj(segundos)} de ${formatoReloj(minutosMinimo * 60)} mínimo';

/// Minutos que faltan para el mínimo, redondeando hacia arriba (0 si ya se
/// cumplió).
int minutosFaltantes(int segundos, int minutosMinimo) {
  final resto = minutosMinimo * 60 - segundos;
  return resto <= 0 ? 0 : (resto + 59) ~/ 60;
}

/// "Faltan X min para el mínimo", o null si ya se cumplió.
String? textoFaltanMinutos(int segundos, int minutosMinimo) {
  final f = minutosFaltantes(segundos, minutosMinimo);
  return f == 0 ? null : 'Faltan $f min para el mínimo';
}

/// true si al terminar ahora la ronda quedaría incompleta (faltan puntos o
/// minutos). Solo es un aviso: quien decide es el servidor.
bool advertirIncompleta({
  required int escaneados,
  required int total,
  required int segundos,
  required int minutosMinimo,
}) => escaneados < total || segundos < minutosMinimo * 60;

/// Motivos para el aviso "La ronda quedará incompleta".
List<String> motivosIncompleta({
  required int escaneados,
  required int total,
  required int segundos,
  required int minutosMinimo,
}) {
  final faltanPuntos = total - escaneados;
  final faltanMin = minutosFaltantes(segundos, minutosMinimo);
  return [
    if (faltanPuntos > 0)
      faltanPuntos == 1
          ? 'Falta 1 punto por escanear.'
          : 'Faltan $faltanPuntos puntos por escanear.',
    if (faltanMin > 0)
      'Faltan $faltanMin min para el mínimo de $minutosMinimo min.',
  ];
}

/// Ajusta el contador en pantalla con los minutos del servidor sin hacerlo
/// saltar hacia atrás: si lo mostrado cae dentro del mismo minuto que
/// informa el servidor, se mantiene; si no, se toma el valor del servidor.
int rebasarSegundos(int mostrados, int segundosServidor) =>
    mostrados >= segundosServidor && mostrados < segundosServidor + 60
    ? mostrados
    : segundosServidor;

/// Contenido del QR de un punto: el texto TAL CUAL de codigo_qr (o null si
/// viene vacío).
String? contenidoQrPunto(String? codigoQr) =>
    codigoQr == null || codigoQr.trim().isEmpty ? null : codigoQr;

/// Valida los minutos de ronda de un puesto (de 5 a 240).
String? validarRondaMinutos(String texto) {
  final n = int.tryParse(texto.trim());
  return n == null || n < minRondaMinutos || n > maxRondaMinutos
      ? 'Escribe un número de $minRondaMinutos a $maxRondaMinutos.'
      : null;
}

// ---------- Chip de situación ----------

/// Tono del chip; la pantalla lo traduce a los colores del tema.
enum TonoRonda { gris, azul, verde, naranja, rojo }

/// Texto y tono del chip según la situación que devuelve el servidor.
({String texto, TonoRonda tono}) chipRonda(String situacion) =>
    switch (situacion) {
      'pendiente' => (texto: 'Pendiente', tono: TonoRonda.gris),
      'en_curso' => (texto: 'En curso', tono: TonoRonda.azul),
      'completa' => (texto: 'Completa', tono: TonoRonda.verde),
      'incompleta' => (texto: 'Incompleta', tono: TonoRonda.naranja),
      'sin_ronda' => (texto: 'Sin ronda', tono: TonoRonda.rojo),
      _ => (texto: situacion, tono: TonoRonda.gris),
    };

// ---------- Modelos ----------

/// Una parada de rondas_del_dia.
class ParadaRonda {
  final String fecha; // yyyy-MM-dd
  final String jefeId;
  final String jefeNombre;
  final String? regionId;
  final String puestoId;
  final String puestoNombre;
  final int orden;
  final String? horaEsperada; // "HH:mm"
  final String? rondaId;
  final String situacion;
  final int puntosTotal;
  final int puntosEscaneados;
  final int minutosRequeridos;
  final DateTime? iniciadaEn; // UTC
  final DateTime? terminadaEn; // UTC
  final double? minutos; // del servidor

  const ParadaRonda({
    required this.fecha,
    required this.jefeId,
    required this.jefeNombre,
    required this.regionId,
    required this.puestoId,
    required this.puestoNombre,
    required this.orden,
    required this.horaEsperada,
    required this.rondaId,
    required this.situacion,
    required this.puntosTotal,
    required this.puntosEscaneados,
    required this.minutosRequeridos,
    required this.iniciadaEn,
    required this.terminadaEn,
    required this.minutos,
  });

  factory ParadaRonda.desdeFila(Map<String, dynamic> f) => ParadaRonda(
    fecha: '${f['fecha'] ?? ''}',
    jefeId: '${f['jefe_id']}',
    jefeNombre: '${f['jefe_nombre'] ?? '(nombre no disponible)'}',
    regionId: _textoONulo(f['region_id']),
    puestoId: '${f['puesto_id']}',
    puestoNombre: '${f['puesto_nombre'] ?? 'Puesto sin nombre'}',
    orden: _entero(f['orden']),
    horaEsperada: _hora(f['hora_esperada']),
    rondaId: _textoONulo(f['ronda_id']),
    situacion: '${f['situacion'] ?? ''}',
    puntosTotal: _entero(f['puntos_total']),
    puntosEscaneados: _entero(f['puntos_escaneados']),
    minutosRequeridos: _entero(f['minutos_requeridos']),
    iniciadaEn: _instante(f['iniciada_en']),
    terminadaEn: _instante(f['terminada_en']),
    minutos: f['minutos'] is num
        ? (f['minutos'] as num).toDouble()
        : double.tryParse('${f['minutos']}'),
  );

  bool get enCurso => situacion == 'en_curso';
  bool get pendiente => situacion == 'pendiente';

  ({String texto, TonoRonda tono}) get chip => chipRonda(situacion);

  String get textoPuntosRonda => textoPuntos(puntosEscaneados, puntosTotal);

  /// Segundos de ronda según el servidor (0 si no los informó).
  int get segundosServidor => ((minutos ?? 0) * 60).round();

  /// "12 min (mínimo 30)" o "Mínimo 30 min" si todavía no hay minutos.
  String get textoMinutos {
    final m = minutos;
    return m == null
        ? 'Mínimo $minutosRequeridos min'
        : '${m.floor()} min (mínimo $minutosRequeridos)';
  }
}

/// Un punto de ronda_progreso. No trae el código QR.
class PuntoProgreso {
  final String puntoId;
  final String nombre;
  final int orden;
  final bool escaneado;
  final DateTime? escaneadoEn; // UTC

  const PuntoProgreso({
    required this.puntoId,
    required this.nombre,
    required this.orden,
    required this.escaneado,
    required this.escaneadoEn,
  });

  factory PuntoProgreso.desdeFila(Map<String, dynamic> f) => PuntoProgreso(
    puntoId: '${f['punto_id']}',
    nombre: '${f['nombre'] ?? 'Punto sin nombre'}',
    orden: _entero(f['orden']),
    escaneado: f['escaneado'] == true,
    escaneadoEn: _instante(f['escaneado_en']),
  );
}

/// Un punto de la tabla puntos_control (solo monitoreo y jefe_operaciones).
class PuntoControl {
  final String id;
  final String puestoId;
  final String nombre;
  final String codigoQr;
  final int orden;
  final bool activo;

  const PuntoControl({
    required this.id,
    required this.puestoId,
    required this.nombre,
    required this.codigoQr,
    required this.orden,
    required this.activo,
  });

  factory PuntoControl.desdeFila(Map<String, dynamic> f) => PuntoControl(
    id: '${f['id']}',
    puestoId: '${f['puesto_id']}',
    nombre: '${f['nombre'] ?? 'Punto sin nombre'}',
    codigoQr: '${f['codigo_qr'] ?? ''}',
    orden: _entero(f['orden']),
    activo: f['activo'] == true,
  );

  /// Lo que va dentro del QR impreso.
  String? get contenidoQr => contenidoQrPunto(codigoQr);
}

/// Respuesta de escanear_punto.
class EscaneoPunto {
  final String punto;
  final int escaneados;
  final int total;
  final int faltan;

  const EscaneoPunto({
    required this.punto,
    required this.escaneados,
    required this.total,
    required this.faltan,
  });

  factory EscaneoPunto.desdeJson(Object? json) {
    final m = json is Map ? Map<String, dynamic>.from(json) : const {};
    final p = m['punto'];
    return EscaneoPunto(
      punto: p is Map ? '${p['nombre'] ?? ''}' : '${p ?? ''}',
      escaneados: _entero(m['escaneados']),
      total: _entero(m['total']),
      faltan: _entero(m['faltan']),
    );
  }

  /// Mensaje corto de éxito.
  String get mensaje {
    final nombre = punto.trim().isEmpty ? 'Punto' : punto.trim();
    if (faltan <= 0) return '$nombre registrado. Ya escaneaste todos.';
    return '$nombre registrado. ${faltan == 1 ? 'Falta 1' : 'Faltan $faltan'}.';
  }
}

class JefeOpcion {
  final String id;
  final String nombre;
  final String codigo;
  const JefeOpcion(this.id, this.nombre, this.codigo);

  String get etiqueta => codigo.isEmpty ? nombre : '$nombre ($codigo)';
}

/// Resultado de una ronda terminada, para la pantalla de resultado.
class ResultadoRonda {
  final String situacion; // completa | incompleta
  final String puestoNombre;
  final int? escaneados;
  final int? total;
  final double? minutos;
  final int? minutosRequeridos;

  const ResultadoRonda({
    required this.situacion,
    required this.puestoNombre,
    this.escaneados,
    this.total,
    this.minutos,
    this.minutosRequeridos,
  });

  bool get completa => situacion == 'completa';
}

// ---------- Orden y conteos ----------

/// Por fecha, jefe, orden y puesto.
List<ParadaRonda> ordenarRondas(List<ParadaRonda> lista) => [...lista]
  ..sort((a, b) {
    final f = a.fecha.compareTo(b.fecha);
    if (f != 0) return f;
    final j = a.jefeNombre.toLowerCase().compareTo(b.jefeNombre.toLowerCase());
    if (j != 0) return j;
    final o = a.orden.compareTo(b.orden);
    if (o != 0) return o;
    return a.puestoNombre.toLowerCase().compareTo(b.puestoNombre.toLowerCase());
  });

({int completas, int incompletas, int sinRonda, int pendientes, int enCurso})
contarRondas(List<ParadaRonda> lista) {
  int n(String s) => lista.where((r) => r.situacion == s).length;
  return (
    completas: n('completa'),
    incompletas: n('incompleta'),
    sinRonda: n('sin_ronda'),
    pendientes: n('pendiente'),
    enCurso: n('en_curso'),
  );
}

// ---------- Servicio ----------

class RondasService {
  const RondasService();

  Future<List<ParadaRonda>> rondasDelDia(String fecha) async {
    final filas = await supabase.rpc(
      'rondas_del_dia',
      params: {'p_fecha': fecha},
    );
    return ordenarRondas([
      for (final f in filas as List) ParadaRonda.desdeFila(_mapa(f)),
    ]);
  }

  /// Ronda en curso del jefe (hoy o, si cruzó la medianoche, ayer).
  Future<ParadaRonda?> rondaEnCurso() async {
    final hoy = hoyHonduras();
    for (final fecha in [hoy, sumarDias(hoy, -1)]) {
      final l = await rondasDelDia(fecha);
      for (final r in l) {
        if (r.enCurso && r.rondaId != null) return r;
      }
    }
    return null;
  }

  /// Fila de rondas_del_dia de una ronda (hoy o ayer), o null.
  Future<ParadaRonda?> paradaDeRonda(String rondaId) async {
    final hoy = hoyHonduras();
    for (final fecha in [hoy, sumarDias(hoy, -1)]) {
      final l = await rondasDelDia(fecha);
      for (final r in l) {
        if (r.rondaId == rondaId) return r;
      }
    }
    return null;
  }

  Future<List<PuntoProgreso>> progreso(String rondaId) async {
    final filas = await supabase.rpc(
      'ronda_progreso',
      params: {'p_ronda_id': rondaId},
    );
    return [for (final f in filas as List) PuntoProgreso.desdeFila(_mapa(f))]
      ..sort((a, b) => a.orden.compareTo(b.orden));
  }

  /// Devuelve el id de la ronda.
  Future<String> iniciarRonda({
    required String puestoId,
    required double latitud,
    required double longitud,
    required String qrPuesto,
  }) async {
    final id = await supabase.rpc(
      'iniciar_ronda',
      params: {
        'p_puesto_id': puestoId,
        'p_latitud': latitud,
        'p_longitud': longitud,
        'p_qr_puesto': qrPuesto,
      },
    );
    return '$id';
  }

  Future<EscaneoPunto> escanearPunto({
    required String rondaId,
    required String qr,
    required double latitud,
    required double longitud,
  }) async {
    final r = await supabase.rpc(
      'escanear_punto',
      params: {
        'p_ronda_id': rondaId,
        'p_qr': qr,
        'p_latitud': latitud,
        'p_longitud': longitud,
      },
    );
    return EscaneoPunto.desdeJson(r);
  }

  /// Devuelve 'completa' o 'incompleta'.
  Future<String> terminarRonda({
    required String rondaId,
    required double latitud,
    required double longitud,
  }) async {
    final r = await supabase.rpc(
      'terminar_ronda',
      params: {
        'p_ronda_id': rondaId,
        'p_latitud': latitud,
        'p_longitud': longitud,
      },
    );
    return '$r';
  }

  Future<String> programarRonda({
    required String jefeId,
    required String fecha,
    required String puestoId,
    int orden = 1,
    String? horaEsperada, // "HH:mm"
  }) async {
    final id = await supabase.rpc(
      'programar_ronda',
      params: {
        'p_jefe_id': jefeId,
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

  /// Jefes regionales activos que el servidor deja ver (RLS decide).
  Future<List<JefeOpcion>> jefesRegionales() async {
    final filas = await supabase
        .from('usuarios')
        .select('id, nombre_completo, codigo_empleado')
        .eq('rol', 'jefe_regional')
        .eq('activo', true)
        .order('nombre_completo', ascending: true);
    return [
      for (final f in filas)
        JefeOpcion(
          '${f['id']}',
          '${f['nombre_completo'] ?? ''}',
          '${f['codigo_empleado'] ?? ''}',
        ),
    ];
  }

  // ---------- Puntos de control ----------

  Future<List<PuntoControl>> puntosDePuesto(String puestoId) async {
    final filas = await supabase
        .from('puntos_control')
        .select('id, puesto_id, nombre, codigo_qr, orden, activo')
        .eq('puesto_id', puestoId)
        .eq('activo', true)
        .order('orden', ascending: true)
        .order('nombre', ascending: true);
    return [for (final f in filas) PuntoControl.desdeFila(f)];
  }

  /// Minutos de ronda del puesto (null si el servidor no los devuelve).
  Future<int?> rondaMinutos(String puestoId) async {
    final f = await supabase
        .from('puestos')
        .select('ronda_minutos')
        .eq('id', puestoId)
        .maybeSingle();
    final v = f?['ronda_minutos'];
    return v is num ? v.toInt() : int.tryParse('$v');
  }

  Future<String> crearPunto({
    required String puestoId,
    required String nombre,
    int orden = 1,
  }) async {
    final id = await supabase.rpc(
      'crear_punto_control',
      params: {'p_puesto_id': puestoId, 'p_nombre': nombre, 'p_orden': orden},
    );
    return '$id';
  }

  Future<void> desactivarPunto(String puntoId) async {
    await supabase.rpc(
      'desactivar_punto_control',
      params: {'p_punto_id': puntoId},
    );
  }

  Future<void> fijarRondaMinutos(String puestoId, int minutos) async {
    await supabase.rpc(
      'fijar_ronda_minutos',
      params: {'p_puesto_id': puestoId, 'p_minutos': minutos},
    );
  }
}

// ---------- Ayudas ----------

int _entero(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

String? _textoONulo(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

String? _hora(Object? v) {
  final s = _textoONulo(v);
  return s == null ? null : horaCorta(s);
}

DateTime? _instante(Object? v) {
  final s = _textoONulo(v);
  return s == null ? null : DateTime.tryParse(s)?.toUtc();
}

Map<String, dynamic> _mapa(Object? f) => Map<String, dynamic>.from(f as Map);
