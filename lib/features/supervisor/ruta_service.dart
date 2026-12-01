// lib/features/supervisor/ruta_service.dart
// Lecturas y llamadas del supervisor. El RLS del servidor ya limita todo al
// supervisor logueado; la app no filtra por usuario ni valida reglas.
import '../../core/fecha_honduras.dart';
import '../../core/supabase.dart';

enum EstadoParada { pendiente, enCurso, completa, incompleta }

extension EstadoParadaTexto on EstadoParada {
  String get texto => switch (this) {
    EstadoParada.pendiente => 'Pendiente',
    EstadoParada.enCurso => 'En curso',
    EstadoParada.completa => 'Completa',
    EstadoParada.incompleta => 'Incompleta',
  };
}

class Parada {
  final int orden;
  final String puestoId;
  final String puestoNombre;
  final EstadoParada estado;
  final String? visitaId;

  const Parada({
    required this.orden,
    required this.puestoId,
    required this.puestoNombre,
    required this.estado,
    required this.visitaId,
  });
}

class Visita {
  final String id;
  final String puestoId;
  final String puestoNombre;
  final String estado;
  final DateTime llegadaEn; // instante del servidor (UTC)

  const Visita({
    required this.id,
    required this.puestoId,
    required this.puestoNombre,
    required this.estado,
    required this.llegadaEn,
  });

  bool get enCurso => estado == 'en_curso';
}

/// Resultado de una visita terminada, leído de la base. El servidor decide el
/// estado; la app solo explica comparando con los límites del puesto.
class ResultadoVisita {
  final String estado; // 'completa' | 'incompleta' | ...
  final int? minutosPermanencia;
  final int? tiempoMinimoMinutos;
  final double? distanciaSalidaMetros;
  final double? radioMetros;

  const ResultadoVisita({
    required this.estado,
    required this.minutosPermanencia,
    required this.tiempoMinimoMinutos,
    required this.distanciaSalidaMetros,
    required this.radioMetros,
  });

  bool get completa => estado == 'completa';

  String get titulo => switch (estado) {
    'completa' => 'Visita completa',
    'incompleta' => 'Visita INCOMPLETA',
    'en_curso' => 'La visita sigue en curso',
    _ => 'Visita: $estado',
  };

  /// Líneas de detalle con datos existentes. `cumple` es false cuando el dato
  /// supera el límite del puesto (posible motivo de visita incompleta).
  List<({String texto, bool cumple})> get detalles {
    final lineas = <({String texto, bool cumple})>[];
    final min = minutosPermanencia;
    if (min != null) {
      final minimo = tiempoMinimoMinutos;
      lineas.add((
        texto: minimo == null
            ? 'Estuviste $min min'
            : 'Estuviste $min min (mínimo $minimo)',
        cumple: minimo == null || min >= minimo,
      ));
    }
    final dist = distanciaSalidaMetros;
    if (dist != null) {
      final radio = radioMetros;
      lineas.add((
        texto: radio == null
            ? 'Saliste a ${dist.round()} m del puesto'
            : 'Saliste a ${dist.round()} m del puesto '
                  '(máximo ${radio.round()} m)',
        cumple: radio == null || dist <= radio,
      ));
    }
    return lineas;
  }
}

class RutaService {
  const RutaService();

  /// Ruta de hoy (fecha de Honduras) ordenada, con el estado de cada puesto
  /// según las visitas de hoy.
  Future<List<Parada>> rutaDeHoy() async {
    final ruta = await supabase
        .from('ruta_diaria')
        .select('orden, puesto_id')
        .eq('fecha', hoyHonduras())
        .order('orden', ascending: true);

    final ids = [for (final r in ruta) r['puesto_id'] as String];
    if (ids.isEmpty) return [];

    final nombres = await _nombresDePuestos(ids);

    final rango = rangoUtcDeHoy();
    final visitas = await supabase
        .from('visitas')
        .select('id, puesto_id, estado, llegada_en')
        .inFilter('puesto_id', ids)
        .gte('llegada_en', rango.desde)
        .lt('llegada_en', rango.hasta)
        .order('llegada_en', ascending: true);

    // Por puesto se queda la visita más reciente de hoy.
    final ultimaPorPuesto = <String, Map<String, dynamic>>{
      for (final v in visitas) v['puesto_id'] as String: v,
    };

    return [
      for (final r in ruta)
        _armarParada(r, nombres, ultimaPorPuesto[r['puesto_id'] as String]),
    ];
  }

  Parada _armarParada(
    Map<String, dynamic> r,
    Map<String, String> nombres,
    Map<String, dynamic>? visita,
  ) {
    final puestoId = r['puesto_id'] as String;
    return Parada(
      orden: (r['orden'] as num?)?.toInt() ?? 0,
      puestoId: puestoId,
      puestoNombre: nombres[puestoId] ?? '(puesto sin nombre)',
      estado: _estado(visita?['estado'] as String?),
      visitaId: visita?['id'] as String?,
    );
  }

  EstadoParada _estado(String? estadoVisita) => switch (estadoVisita) {
    'en_curso' => EstadoParada.enCurso,
    'completa' => EstadoParada.completa,
    'incompleta' => EstadoParada.incompleta,
    _ => EstadoParada.pendiente,
  };

  /// Visita con estado 'en_curso' del supervisor (la más reciente), o null.
  Future<Visita?> visitaEnCurso() async {
    final fila = await supabase
        .from('visitas')
        .select('id, puesto_id, estado, llegada_en')
        .eq('estado', 'en_curso')
        .order('llegada_en', ascending: false)
        .limit(1)
        .maybeSingle();
    return fila == null ? null : _armarVisita(fila);
  }

  Future<Visita> obtenerVisita(String visitaId) async {
    final fila = await supabase
        .from('visitas')
        .select('id, puesto_id, estado, llegada_en')
        .eq('id', visitaId)
        .single();
    return _armarVisita(fila);
  }

  /// Registra la llegada. El servidor valida hora, distancia, QR y ruta.
  /// Devuelve el id (uuid) de la visita creada.
  Future<String> registrarLlegada({
    required String puestoId,
    required double latitud,
    required double longitud,
    required String codigoQr,
  }) async {
    final id = await supabase.rpc(
      'registrar_llegada',
      params: {
        'p_puesto_id': puestoId,
        'p_latitud': latitud,
        'p_longitud': longitud,
        'p_codigo_qr': codigoQr,
      },
    );
    return '$id';
  }

  /// Termina la visita. El servidor valida guardias sin marcar, estadía y
  /// distancia, y decide si queda completa o incompleta.
  Future<void> terminarVisita({
    required String visitaId,
    required double latitud,
    required double longitud,
  }) async {
    await supabase.rpc(
      'terminar_visita',
      params: {
        'p_visita_id': visitaId,
        'p_latitud': latitud,
        'p_longitud': longitud,
      },
    );
  }

  /// Lee el estado real de la visita y los límites de su puesto.
  Future<ResultadoVisita> resultadoVisita(String visitaId) async {
    final v = await supabase
        .from('visitas')
        .select('estado, minutos_permanencia, distancia_salida_metros, puesto_id')
        .eq('id', visitaId)
        .single();
    final p = await supabase
        .from('puestos')
        .select('tiempo_minimo_minutos, radio_metros')
        .eq('id', v['puesto_id'] as String)
        .maybeSingle();
    return ResultadoVisita(
      estado: '${v['estado']}',
      minutosPermanencia: (v['minutos_permanencia'] as num?)?.toInt(),
      tiempoMinimoMinutos: (p?['tiempo_minimo_minutos'] as num?)?.toInt(),
      distanciaSalidaMetros: (v['distancia_salida_metros'] as num?)
          ?.toDouble(),
      radioMetros: (p?['radio_metros'] as num?)?.toDouble(),
    );
  }

  Future<Visita> _armarVisita(Map<String, dynamic> f) async {
    final puestoId = f['puesto_id'] as String;
    final nombres = await _nombresDePuestos([puestoId]);
    return Visita(
      id: f['id'] as String,
      puestoId: puestoId,
      puestoNombre: nombres[puestoId] ?? '(puesto sin nombre)',
      estado: '${f['estado']}',
      llegadaEn: DateTime.parse(f['llegada_en'] as String).toUtc(),
    );
  }

  Future<Map<String, String>> _nombresDePuestos(List<String> ids) async {
    final puestos = await supabase
        .from('puestos')
        .select('id, nombre')
        .inFilter('id', ids);
    return {for (final p in puestos) p['id'] as String: '${p['nombre'] ?? ''}'};
  }
}
