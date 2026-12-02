// lib/features/monitoreo/monitoreo_service.dart
// Datos del panel de monitoreo (roles monitoreo y jefe_operaciones).
// Mismo estilo que el resto del proyecto: selects simples y los nombres
// (puesto, supervisor, guardia) se buscan aparte por id. Si el servidor no
// devuelve algún nombre (por ejemplo, por RLS), NO se oculta: se agrega un
// aviso visible en pantalla.
import '../../core/fecha_honduras.dart';
import '../../core/supabase.dart';
import '../supervisor/ruta_service.dart';

// ---------- Alertas ----------

const tiposAlerta = [
  'novedad_grave',
  'dotacion_baja',
  'salida_fuera_radio',
  'guardia_ausente',
  'sin_guardia_en_turno',
  'guardia_tarde',
  'supervisor_tarde',
  'presente_sin_carnet',
  'visita_corta',
  'ronda_incompleta',
  'reporte_jefe',
  'baja_automatica',
  'guardia_riesgo_baja',
  'reporte_ausencia',
];

String nombreTipoAlerta(String tipo) => switch (tipo) {
  'guardia_ausente' => 'Guardia ausente',
  'presente_sin_carnet' => 'Sin carnet',
  'guardia_tarde' => 'Guardia tarde',
  'supervisor_tarde' => 'Supervisor tarde',
  'visita_corta' => 'Visita corta',
  'salida_fuera_radio' => 'Salida fuera del radio',
  'sin_guardia_en_turno' => 'Sin guardia en turno',
  'novedad_grave' => 'Novedad grave',
  'dotacion_baja' => 'Dotación baja',
  'ronda_incompleta' => 'Ronda incompleta',
  'reporte_jefe' => 'Reporte de jefe',
  'baja_automatica' => 'Baja automática',
  'guardia_riesgo_baja' => 'Riesgo de baja',
  'reporte_ausencia' => 'Reporte de ausencia',
  _ => tipo,
};

/// Explicación corta de las alertas de bajas y reportes (vacío en las demás).
String descripcionTipoAlerta(String tipo) => switch (tipo) {
  'baja_automatica' =>
    'El guardia fue dado de baja por 3 faltas seguidas sin justificar.',
  'guardia_riesgo_baja' => 'Lleva 2 días seguidos de falta.',
  'reporte_ausencia' => 'Pendiente de verificar por RRHH.',
  _ => '',
};

/// Color de la alerta en pantalla.
enum TonoAlerta { rojo, naranja, azul }

TonoAlerta tonoAlerta(String tipo) => tipo == 'reporte_ausencia'
    ? TonoAlerta.azul
    : esAlertaRoja(tipo)
    ? TonoAlerta.rojo
    : TonoAlerta.naranja;

/// Tipos que se muestran en rojo.
bool esAlertaRoja(String tipo) =>
    tipo == 'novedad_grave' ||
    tipo == 'salida_fuera_radio' ||
    tipo == 'reporte_jefe' ||
    tipo == 'baja_automatica';

/// Tipos de alerta cuyo responsable es un jefe regional.
bool esAlertaDeJefe(String tipo) =>
    tipo == 'ronda_incompleta' || tipo == 'reporte_jefe';

class Alerta {
  final String id;
  final String tipo;
  final String mensaje;
  final String puesto;
  final String supervisor;
  final bool atendida;
  final DateTime creadoEn; // UTC
  final DateTime? atendidaEn; // UTC

  const Alerta({
    required this.id,
    required this.tipo,
    required this.mensaje,
    required this.puesto,
    required this.supervisor,
    required this.atendida,
    required this.creadoEn,
    required this.atendidaEn,
  });
}

/// Pendientes primero (más nuevas arriba); luego atendidas (atendida más
/// reciente arriba).
List<Alerta> ordenarAlertas(List<Alerta> alertas) {
  final pendientes = alertas.where((a) => !a.atendida).toList()
    ..sort((a, b) => b.creadoEn.compareTo(a.creadoEn));
  final atendidas = alertas.where((a) => a.atendida).toList()
    ..sort(
      (a, b) =>
          (b.atendidaEn ?? b.creadoEn).compareTo(a.atendidaEn ?? a.creadoEn),
    );
  return [...pendientes, ...atendidas];
}

/// Filtra por los tipos elegidos. Sin tipos elegidos = todas.
List<Alerta> filtrarPorTipo(List<Alerta> alertas, Set<String> tipos) =>
    tipos.isEmpty
    ? alertas
    : alertas.where((a) => tipos.contains(a.tipo)).toList();

// ---------- Visitas ----------

class VisitaMonitoreo {
  final String id;
  final String puesto;
  final String supervisor;
  final String estado; // en_curso | completa | incompleta
  final DateTime llegadaEn; // UTC
  final DateTime? salidaEn; // UTC
  final int? minutosPermanencia;
  final double? distanciaSalidaMetros;
  final int? tiempoMinimoMinutos;
  final double? radioMetros;

  const VisitaMonitoreo({
    required this.id,
    required this.puesto,
    required this.supervisor,
    required this.estado,
    required this.llegadaEn,
    required this.salidaEn,
    required this.minutosPermanencia,
    required this.distanciaSalidaMetros,
    required this.tiempoMinimoMinutos,
    required this.radioMetros,
  });

  bool get enCurso => estado == 'en_curso';
  bool get incompleta => estado == 'incompleta';

  String get estadoTexto => switch (estado) {
    'en_curso' => 'En curso',
    'completa' => 'Completa',
    'incompleta' => 'Incompleta',
    _ => estado,
  };

  /// Minutos en el puesto: los del servidor si ya salió; si está en curso,
  /// los transcurridos desde la llegada.
  int minutos([DateTime? ahora]) {
    if (!enCurso && minutosPermanencia != null) return minutosPermanencia!;
    final m = (ahora ?? DateTime.now()).toUtc().difference(llegadaEn).inMinutes;
    return m < 0 ? 0 : m;
  }

  ResultadoVisita get _resultado => ResultadoVisita(
    estado: estado,
    minutosPermanencia: minutosPermanencia,
    tiempoMinimoMinutos: tiempoMinimoMinutos,
    distanciaSalidaMetros: distanciaSalidaMetros,
    radioMetros: radioMetros,
  );

  /// Datos de permanencia y salida (con si cumplen o no el límite).
  List<({String texto, bool cumple})> get detalles => _resultado.detalles;

  /// Motivos derivados de una visita incompleta (vacío si no aplica).
  List<String> get motivosIncompleta => motivosDeIncompleta(
    minutos: minutosPermanencia,
    minimo: tiempoMinimoMinutos,
    distancia: distanciaSalidaMetros,
    radio: radioMetros,
  );
}

/// Motivos por los que una visita pudo quedar incompleta: estadía menor al
/// mínimo del puesto o salida más lejos que el radio.
List<String> motivosDeIncompleta({
  required int? minutos,
  required int? minimo,
  required double? distancia,
  required double? radio,
}) {
  final r = ResultadoVisita(
    estado: 'incompleta',
    minutosPermanencia: minutos,
    tiempoMinimoMinutos: minimo,
    distanciaSalidaMetros: distancia,
    radioMetros: radio,
  );
  return [
    for (final d in r.detalles)
      if (!d.cumple) d.texto,
  ];
}

/// En curso arriba; luego completas e incompletas. Dentro de cada grupo,
/// la llegada más reciente arriba.
List<VisitaMonitoreo> ordenarVisitas(List<VisitaMonitoreo> visitas) {
  int grupo(VisitaMonitoreo v) => switch (v.estado) {
    'en_curso' => 0,
    'completa' => 1,
    'incompleta' => 2,
    _ => 3,
  };
  return [...visitas]..sort((a, b) {
    final g = grupo(a).compareTo(grupo(b));
    return g != 0 ? g : b.llegadaEn.compareTo(a.llegadaEn);
  });
}

// ---------- Detalle de visita ----------

class AsistenciaDetalle {
  final String guardia;
  final String estado; // asistio | tardo | no_asistio
  final int minutosTarde;
  final bool sinCarnet;
  final String? fotoRuta;
  final String? motivoAusencia;

  const AsistenciaDetalle({
    required this.guardia,
    required this.estado,
    required this.minutosTarde,
    required this.sinCarnet,
    required this.fotoRuta,
    required this.motivoAusencia,
  });

  String get estadoTexto => switch (estado) {
    'asistio' => 'Presente',
    'tardo' => 'Tardó ($minutosTarde min)',
    'no_asistio' => 'Ausente',
    _ => estado,
  };
}

class NovedadDetalle {
  final String texto;
  final bool grave;
  final String? fotoRuta;
  final DateTime? creadoEn;

  const NovedadDetalle({
    required this.texto,
    required this.grave,
    required this.fotoRuta,
    required this.creadoEn,
  });
}

class DetalleVisita {
  final List<AsistenciaDetalle> asistencias;
  final List<NovedadDetalle> novedades;
  final List<String> avisos;

  const DetalleVisita({
    required this.asistencias,
    required this.novedades,
    required this.avisos,
  });
}

/// Resultado de una lectura con avisos visibles (nombres no devueltos, etc.).
class ConAvisos<T> {
  final T datos;
  final List<String> avisos;
  const ConAvisos(this.datos, this.avisos);
}

// ---------- Servicio ----------

class MonitoreoService {
  const MonitoreoService();

  /// Alertas pendientes (todas) y atendidas hoy (día de Honduras), ordenadas.
  Future<ConAvisos<List<Alerta>>> alertas() async {
    const columnas =
        'id, tipo, puesto_id, supervisor_id, mensaje, atendida, atendida_en, '
        'creado_en';
    final rango = rangoUtcDeHoy();
    final pendientes = await supabase
        .from('alertas')
        .select(columnas)
        .eq('atendida', false)
        .order('creado_en', ascending: false)
        .limit(300);
    final atendidas = await supabase
        .from('alertas')
        .select(columnas)
        .eq('atendida', true)
        .gte('atendida_en', rango.desde)
        .lt('atendida_en', rango.hasta)
        .order('atendida_en', ascending: false);
    final filas = [...pendientes, ...atendidas];

    final avisos = <String>[];
    final puestos = await _nombres(
      tabla: 'puestos',
      columna: 'nombre',
      ids: _ids(filas, 'puesto_id'),
      queEs: 'puesto(s)',
      avisos: avisos,
    );
    final supervisores = await _nombres(
      tabla: 'usuarios',
      columna: 'nombre_completo',
      ids: _ids(filas, 'supervisor_id'),
      queEs: 'supervisor(es)',
      avisos: avisos,
    );

    final lista = [
      for (final f in filas)
        Alerta(
          id: '${f['id']}',
          tipo: '${f['tipo']}',
          mensaje: '${f['mensaje'] ?? ''}',
          puesto: _nombreO(puestos, f['puesto_id'], 'Sin puesto'),
          supervisor: _nombreO(
            supervisores,
            f['supervisor_id'],
            'Sin supervisor',
          ),
          atendida: f['atendida'] == true,
          creadoEn: DateTime.parse('${f['creado_en']}').toUtc(),
          atendidaEn: f['atendida_en'] == null
              ? null
              : DateTime.parse('${f['atendida_en']}').toUtc(),
        ),
    ];
    return ConAvisos(ordenarAlertas(lista), avisos);
  }

  Future<void> atenderAlerta(String alertaId) async {
    await supabase.rpc('atender_alerta', params: {'p_alerta_id': alertaId});
  }

  /// Visitas con llegada en el día de hoy de Honduras, ordenadas.
  Future<ConAvisos<List<VisitaMonitoreo>>> visitasDeHoy() async {
    final rango = rangoUtcDeHoy();
    final filas = await supabase
        .from('visitas')
        .select(
          'id, puesto_id, supervisor_id, estado, llegada_en, salida_en, '
          'minutos_permanencia, distancia_salida_metros',
        )
        .gte('llegada_en', rango.desde)
        .lt('llegada_en', rango.hasta)
        .order('llegada_en', ascending: false);

    final avisos = <String>[];
    final idsPuestos = _ids(filas, 'puesto_id');
    final puestos = idsPuestos.isEmpty
        ? const <Map<String, dynamic>>[]
        : await supabase
              .from('puestos')
              .select('id, nombre, tiempo_minimo_minutos, radio_metros')
              .inFilter('id', idsPuestos);
    final puestoPorId = {for (final p in puestos) '${p['id']}': p};
    final faltanPuestos = idsPuestos.where(
      (id) => !puestoPorId.containsKey(id),
    );
    if (faltanPuestos.isNotEmpty) {
      avisos.add(_avisoFaltan(faltanPuestos.length, 'puesto(s)', 'puestos'));
    }
    final supervisores = await _nombres(
      tabla: 'usuarios',
      columna: 'nombre_completo',
      ids: _ids(filas, 'supervisor_id'),
      queEs: 'supervisor(es)',
      avisos: avisos,
    );

    final lista = [
      for (final f in filas)
        _armarVisita(f, puestoPorId['${f['puesto_id']}'], supervisores),
    ];
    return ConAvisos(ordenarVisitas(lista), avisos);
  }

  VisitaMonitoreo _armarVisita(
    Map<String, dynamic> f,
    Map<String, dynamic>? puesto,
    Map<String, String> supervisores,
  ) => VisitaMonitoreo(
    id: '${f['id']}',
    puesto: '${puesto?['nombre'] ?? 'Puesto sin nombre'}',
    supervisor: _nombreO(supervisores, f['supervisor_id'], 'Sin supervisor'),
    estado: '${f['estado']}',
    llegadaEn: DateTime.parse('${f['llegada_en']}').toUtc(),
    salidaEn: f['salida_en'] == null
        ? null
        : DateTime.parse('${f['salida_en']}').toUtc(),
    minutosPermanencia: (f['minutos_permanencia'] as num?)?.toInt(),
    distanciaSalidaMetros: (f['distancia_salida_metros'] as num?)?.toDouble(),
    tiempoMinimoMinutos: (puesto?['tiempo_minimo_minutos'] as num?)?.toInt(),
    radioMetros: (puesto?['radio_metros'] as num?)?.toDouble(),
  );

  /// Guardias marcados y novedades de una visita.
  Future<DetalleVisita> detalleVisita(String visitaId) async {
    final asistencias = await supabase
        .from('asistencias')
        .select(
          'guardia_id, estado, minutos_tarde, sin_carnet, '
          'foto_evidencia_ruta, motivo_ausencia',
        )
        .eq('visita_id', visitaId);
    final novedades = await supabase
        .from('novedades')
        .select('texto, grave, foto_ruta, creado_en')
        .eq('visita_id', visitaId)
        .order('creado_en', ascending: true);

    final avisos = <String>[];
    final guardias = await _nombres(
      tabla: 'guardias',
      columna: 'nombre_completo',
      ids: _ids(asistencias, 'guardia_id'),
      queEs: 'guardia(s)',
      avisos: avisos,
    );

    String? ruta(Object? v) {
      final s = v?.toString() ?? '';
      return s.isEmpty ? null : s;
    }

    return DetalleVisita(
      asistencias: [
        for (final a in asistencias)
          AsistenciaDetalle(
            guardia: _nombreO(guardias, a['guardia_id'], 'Guardia sin nombre'),
            estado: '${a['estado']}',
            minutosTarde: (a['minutos_tarde'] as num?)?.toInt() ?? 0,
            sinCarnet: a['sin_carnet'] == true,
            fotoRuta: ruta(a['foto_evidencia_ruta']),
            motivoAusencia: ruta(a['motivo_ausencia']),
          ),
      ],
      novedades: [
        for (final n in novedades)
          NovedadDetalle(
            texto: '${n['texto'] ?? ''}',
            grave: n['grave'] == true,
            fotoRuta: ruta(n['foto_ruta']),
            creadoEn: n['creado_en'] == null
                ? null
                : DateTime.parse('${n['creado_en']}').toUtc(),
          ),
      ],
      avisos: avisos,
    );
  }

  /// URL firmada de 60 s para una foto del bucket privado 'evidencias'.
  Future<String> urlEvidencia(String ruta) =>
      supabase.storage.from('evidencias').createSignedUrl(ruta, 60);

  // ---------- Ayudas ----------

  List<String> _ids(List<Map<String, dynamic>> filas, String columna) => {
    for (final f in filas)
      if (f[columna] != null) '${f[columna]}',
  }.toList();

  String _nombreO(Map<String, String> nombres, Object? id, String siNulo) {
    if (id == null) return siNulo;
    return nombres['$id'] ?? '(nombre no disponible)';
  }

  Future<Map<String, String>> _nombres({
    required String tabla,
    required String columna,
    required List<String> ids,
    required String queEs,
    required List<String> avisos,
  }) async {
    if (ids.isEmpty) return {};
    final filas = await supabase
        .from(tabla)
        .select('id, $columna')
        .inFilter('id', ids);
    final mapa = {for (final f in filas) '${f['id']}': '${f[columna] ?? ''}'};
    final faltan = ids.where((id) => !mapa.containsKey(id)).length;
    if (faltan > 0) avisos.add(_avisoFaltan(faltan, queEs, tabla));
    return mapa;
  }

  String _avisoFaltan(int n, String queEs, String tabla) =>
      'El servidor no devolvió el nombre de $n $queEs (tabla "$tabla"). '
      'Puede faltar un permiso de lectura (RLS) para este rol.';
}
