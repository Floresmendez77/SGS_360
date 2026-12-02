// lib/features/supervisor/lista_service.dart
// Pase de lista: lectura de guardias del puesto y su estado en la visita,
// subida de la foto de evidencia y llamada a registrar_asistencia.
// La app NO valida reglas: el servidor decide y su mensaje se muestra tal cual.
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/fecha_honduras.dart';
import '../../core/supabase.dart';
import '../rrhh/rrhh_service.dart' show textoHoraLlegada;

enum EstadoAsistencia { pendiente, presente, tardo, ausente }

/// Convierte la columna `asistencias.estado` en el estado de la lista.
/// Sin fila (null) = pendiente.
EstadoAsistencia estadoDesdeTexto(String? estado) => switch (estado) {
  'asistio' => EstadoAsistencia.presente,
  'tardo' => EstadoAsistencia.tardo,
  'no_asistio' => EstadoAsistencia.ausente,
  _ => EstadoAsistencia.pendiente,
};

/// Hasta dos iniciales del nombre, en mayúsculas.
String inicialesDe(String nombre) {
  final partes = nombre.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  final letras = partes.take(2).map((p) => p[0].toUpperCase()).join();
  return letras.isEmpty ? '?' : letras;
}

/// Ruta del archivo dentro del bucket 'evidencias' (sin el nombre del bucket):
/// `<empresa_id>/<uid>/<base>_<ms>.jpg`
String rutaEvidencia({
  required String empresaId,
  required String uid,
  required String base,
  required DateTime momento,
}) => '$empresaId/$uid/${base}_${momento.millisecondsSinceEpoch}.jpg';

/// Guardias que faltan por marcar: pendientes, en turno ahora y sin día
/// libre (misma regla que usa el servidor, más los días libres). Solo para
/// avisar; el servidor decide.
int contarSinMarcar(List<GuardiaEnLista> lista, [DateTime? ahora]) => lista
    .where(
      (g) =>
          g.estado == EstadoAsistencia.pendiente &&
          g.enTurno(ahora) &&
          !g.diaLibreHoy(ahora),
    )
    .length;

/// Cupo en 3 dígitos: 1 → "001".
String numeroCupo(int cupo) => cupo.toString().padLeft(3, '0');

/// "Cupo 001".
String textoCupo(int cupo) => 'Cupo ${numeroCupo(cupo)}';

/// "Presentes X de Y"; si la dotación es 0 (o no se sabe), "Presentes X".
String textoPresentes(int presentes, int dotacion) =>
    dotacion > 0 ? 'Presentes $presentes de $dotacion' : 'Presentes $presentes';

/// Presentes y tardes de la lista (los que tienen cupo).
int contarPresentes(List<GuardiaEnLista> lista) => lista
    .where(
      (g) =>
          g.estado == EstadoAsistencia.presente ||
          g.estado == EstadoAsistencia.tardo,
    )
    .length;

/// "A tiempo" o "Con X minutos tarde".
String textoPuntualidad(EstadoAsistencia estado, int minutosTarde) =>
    estado == EstadoAsistencia.tardo
    ? 'Con $minutosTarde minutos tarde'
    : 'A tiempo';

class GuardiaEnLista {
  final String asignacionId;
  final String nombre;
  final String fotoRuta;
  final String horaEntrada; // "HH:mm:ss"
  final String horaSalida;
  final List<int> diasLibres; // 1 = lunes ... 7 = domingo
  final EstadoAsistencia estado;
  final int minutosTarde;
  final bool sinCarnet;
  final int? cupo; // null si no asistió o sin marcar
  final String? horaLlegada; // "HH:mm" en hora de Honduras
  final String guardiaId; // para cruzar con ausencias_del_puesto

  const GuardiaEnLista({
    required this.asignacionId,
    this.guardiaId = '',
    required this.nombre,
    required this.fotoRuta,
    required this.horaEntrada,
    required this.horaSalida,
    required this.diasLibres,
    required this.estado,
    required this.minutosTarde,
    required this.sinCarnet,
    this.cupo,
    this.horaLlegada,
  });

  String get turno => '${horaCorta(horaEntrada)} a ${horaCorta(horaSalida)}';

  String get textoEstado => switch (estado) {
    EstadoAsistencia.pendiente => 'Pendiente',
    EstadoAsistencia.presente => 'Presente',
    EstadoAsistencia.tardo => 'Tardó ($minutosTarde min)',
    EstadoAsistencia.ausente => 'Ausente',
  };

  bool get tieneFoto => fotoRuta.isNotEmpty && fotoRuta != 'pendiente.jpg';

  /// Solo para mostrar; el servidor valida.
  bool diaLibreHoy([DateTime? ahora]) =>
      diasLibres.contains(diaSemanaHonduras(ahora));

  /// Solo para mostrar; el servidor valida.
  bool enTurno([DateTime? ahora]) =>
      estaEnTurno(horaEntrada, horaSalida, ahora);
}

class ListaService {
  const ListaService();

  /// Guardias activos con asignación vigente hoy (fecha de Honduras) en el
  /// puesto, con su estado en la visita indicada.
  Future<List<GuardiaEnLista>> cargarLista({
    required String visitaId,
    required String puestoId,
  }) async {
    final hoy = hoyHonduras();
    final asignaciones = await supabase
        .from('asignaciones_guardia')
        .select(
          'id, guardia_id, hora_entrada, hora_salida, dias_libres, '
          'guardias(nombre_completo, foto_ruta, activo)',
        )
        .eq('puesto_id', puestoId)
        .lte('fecha_inicio', hoy)
        .or('fecha_fin.is.null,fecha_fin.gte.$hoy')
        .order('hora_entrada', ascending: true);

    final asistencias = await supabase
        .from('asistencias')
        .select(
          'asignacion_id, estado, minutos_tarde, sin_carnet, cupo, '
          'hora_llegada',
        )
        .eq('visita_id', visitaId);
    final porAsignacion = <String, Map<String, dynamic>>{
      for (final a in asistencias) '${a['asignacion_id']}': a,
    };

    final lista = <GuardiaEnLista>[];
    for (final a in asignaciones) {
      var g = a['guardias'];
      if (g is List) g = g.isEmpty ? null : g.first;
      // Inactivos no se muestran.
      if (g is! Map || g['activo'] != true) continue;
      final id = '${a['id']}';
      final asistencia = porAsignacion[id];
      lista.add(
        GuardiaEnLista(
          asignacionId: id,
          guardiaId: '${a['guardia_id'] ?? ''}',
          nombre: '${g['nombre_completo'] ?? ''}',
          fotoRuta: '${g['foto_ruta'] ?? ''}',
          horaEntrada: '${a['hora_entrada'] ?? ''}',
          horaSalida: '${a['hora_salida'] ?? ''}',
          diasLibres: [
            for (final d in (a['dias_libres'] as List?) ?? const [])
              (d as num).toInt(),
          ],
          estado: estadoDesdeTexto(asistencia?['estado'] as String?),
          minutosTarde: (asistencia?['minutos_tarde'] as num?)?.toInt() ?? 0,
          sinCarnet: asistencia?['sin_carnet'] == true,
          cupo: (asistencia?['cupo'] as num?)?.toInt(),
          horaLlegada: textoHoraLlegada(asistencia?['hora_llegada']),
        ),
      );
    }
    return lista;
  }

  /// Dotación requerida del puesto (puestos.dotacion_requerida). Si no se
  /// puede leer, devuelve 0 y el resumen solo muestra los presentes.
  Future<int> dotacionRequerida(String puestoId) async {
    try {
      final fila = await supabase
          .from('puestos')
          .select('dotacion_requerida')
          .eq('id', puestoId)
          .maybeSingle();
      return (fila?['dotacion_requerida'] as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// URL firmada (1 hora) de la foto del guardia en el bucket privado.
  Future<String> urlFotoGuardia(String fotoRuta) =>
      supabase.storage.from('guardias').createSignedUrl(fotoRuta, 3600);

  /// Sube la foto en vivo de un pase de lista. Devuelve la ruta guardada.
  Future<String> subirEvidencia({
    required String visitaId,
    required String asignacionId,
    required Uint8List bytes,
  }) => subirFotoEvidencia(base: '${visitaId}_$asignacionId', bytes: bytes);

  /// Sube una foto al bucket 'evidencias' en la carpeta del usuario y
  /// devuelve la ruta guardada (sin el nombre del bucket).
  Future<String> subirFotoEvidencia({
    required String base,
    required Uint8List bytes,
  }) async {
    final uid = supabase.auth.currentUser!.id;
    final fila = await supabase
        .from('usuarios')
        .select('empresa_id')
        .eq('id', uid)
        .single();
    final ruta = rutaEvidencia(
      empresaId: '${fila['empresa_id']}',
      uid: uid,
      base: base,
      momento: DateTime.now(),
    );
    await supabase.storage
        .from('evidencias')
        .uploadBinary(
          ruta,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'),
        );
    return ruta;
  }

  Future<void> registrarAsistencia({
    required String visitaId,
    required String asignacionId,
    required bool presente,
    String? codigoCarnet,
    String? fotoRuta,
    String? motivo,
    int minutosTarde = 0,
  }) async {
    await supabase.rpc(
      'registrar_asistencia',
      params: {
        'p_visita_id': visitaId,
        'p_asignacion_id': asignacionId,
        'p_presente': presente,
        'p_codigo_carnet': codigoCarnet,
        'p_foto_ruta': fotoRuta,
        'p_motivo': motivo,
        'p_minutos_tarde': minutosTarde,
      },
    );
  }
}
