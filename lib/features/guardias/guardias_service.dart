// lib/features/guardias/guardias_service.dart
// Guardias: lectura (lista, detalle, DNI privado, puestos), fotos en el bucket
// "guardias" y las funciones del servidor (migración 004). NUNCA se hace
// insert/update directo sobre guardias ni asignaciones_guardia.
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/supabase.dart';
import '../rrhh/rrhh_service.dart' show validarMotivo;

const bucketGuardias = 'guardias';

/// Firmas confirmadas en la base:
///   generar_qr_carnet(p_guardia_id uuid) -> text
///   anular_carnet(p_guardia_id uuid, p_motivo text) -> void
const paramGuardiaCarnet = 'p_guardia_id';

class GuardiaResumen {
  final String id;
  final String nombre;
  final String codigoCarnet;
  final String fotoRuta;
  final bool activo;
  final String? puesto; // puesto de la asignación vigente hoy

  const GuardiaResumen({
    required this.id,
    required this.nombre,
    required this.codigoCarnet,
    required this.fotoRuta,
    required this.activo,
    required this.puesto,
  });
}

class Turno {
  final String asignacionId;
  final String puestoId;
  final String puesto;
  final String horaEntrada; // "HH:MM:SS"
  final String horaSalida;
  final List<int> diasLibres;
  final String fechaInicio;
  final String? fechaFin;

  const Turno({
    required this.asignacionId,
    required this.puestoId,
    required this.puesto,
    required this.horaEntrada,
    required this.horaSalida,
    required this.diasLibres,
    required this.fechaInicio,
    required this.fechaFin,
  });

  String get horario => '${horaCorta(horaEntrada)} a ${horaCorta(horaSalida)}';
}

class GuardiaDetalle {
  final GuardiaResumen guardia;
  final Turno? turno; // asignación vigente hoy
  final Turno? proximo; // asignación que empieza más adelante, si hay
  final String? dni; // solo si guardias_privado devolvió fila

  const GuardiaDetalle({
    required this.guardia,
    required this.turno,
    required this.proximo,
    required this.dni,
  });
}

class Puesto {
  final String id;
  final String nombre;

  const Puesto(this.id, this.nombre);
}

List<int> _dias(Object? v) => [
  for (final d in (v as List?) ?? const []) (d as num).toInt(),
];

class GuardiasService {
  const GuardiasService();

  // ---------- Lectura ----------

  Future<String> empresaIdActual() async {
    final uid = supabase.auth.currentUser!.id;
    final fila = await supabase
        .from('usuarios')
        .select('empresa_id')
        .eq('id', uid)
        .single();
    return '${fila['empresa_id']}';
  }

  Future<List<GuardiaResumen>> listar() async {
    final hoy = hoyHonduras();
    final guardias = await supabase
        .from('guardias')
        .select('id, nombre_completo, codigo_carnet, foto_ruta, activo')
        .order('nombre_completo', ascending: true);
    final asignaciones = await supabase
        .from('asignaciones_guardia')
        .select('guardia_id, puesto_id, fecha_inicio')
        .lte('fecha_inicio', hoy)
        .or('fecha_fin.is.null,fecha_fin.gte.$hoy')
        .order('fecha_inicio', ascending: true);
    final puestoDe = <String, String>{
      for (final a in asignaciones) '${a['guardia_id']}': '${a['puesto_id']}',
    };
    final nombres = await _nombresPuestos(puestoDe.values.toSet());
    return [
      for (final g in guardias)
        GuardiaResumen(
          id: '${g['id']}',
          nombre: '${g['nombre_completo'] ?? ''}',
          codigoCarnet: '${g['codigo_carnet'] ?? ''}',
          fotoRuta: '${g['foto_ruta'] ?? ''}',
          activo: g['activo'] == true,
          puesto: nombres[puestoDe['${g['id']}']],
        ),
    ];
  }

  Future<Map<String, String>> _nombresPuestos(Set<String> ids) async {
    if (ids.isEmpty) return const {};
    final filas = await supabase
        .from('puestos')
        .select('id, nombre')
        .inFilter('id', ids.toList());
    return {for (final p in filas) '${p['id']}': '${p['nombre'] ?? ''}'};
  }

  Future<GuardiaDetalle> detalle(String guardiaId) async {
    final hoy = hoyHonduras();
    final g = await supabase
        .from('guardias')
        .select('id, nombre_completo, codigo_carnet, foto_ruta, activo')
        .eq('id', guardiaId)
        .single();
    final asignaciones = await supabase
        .from('asignaciones_guardia')
        .select(
          'id, puesto_id, hora_entrada, hora_salida, dias_libres, '
          'fecha_inicio, fecha_fin',
        )
        .eq('guardia_id', guardiaId)
        .or('fecha_fin.is.null,fecha_fin.gte.$hoy')
        .order('fecha_inicio', ascending: true);
    // Para el resto de roles devuelve 0 filas (RLS): entonces no hay DNI.
    final privado = await supabase
        .from('guardias_privado')
        .select('dni')
        .eq('guardia_id', guardiaId)
        .maybeSingle();
    final nombres = await _nombresPuestos({
      for (final a in asignaciones) '${a['puesto_id']}',
    });
    Turno turno(Map<String, dynamic> a) => Turno(
      asignacionId: '${a['id']}',
      puestoId: '${a['puesto_id']}',
      puesto: nombres['${a['puesto_id']}'] ?? '(puesto)',
      horaEntrada: '${a['hora_entrada'] ?? ''}',
      horaSalida: '${a['hora_salida'] ?? ''}',
      diasLibres: _dias(a['dias_libres']),
      fechaInicio: '${a['fecha_inicio']}',
      fechaFin: a['fecha_fin']?.toString(),
    );
    Turno? vigente;
    Turno? proximo;
    for (final a in asignaciones) {
      final t = turno(a);
      if (t.fechaInicio.compareTo(hoy) <= 0) {
        vigente = t; // la más reciente que ya empezó
      } else {
        proximo ??= t;
      }
    }
    final dni = privado?['dni'];
    return GuardiaDetalle(
      guardia: GuardiaResumen(
        id: '${g['id']}',
        nombre: '${g['nombre_completo'] ?? ''}',
        codigoCarnet: '${g['codigo_carnet'] ?? ''}',
        fotoRuta: '${g['foto_ruta'] ?? ''}',
        activo: g['activo'] == true,
        puesto: vigente?.puesto,
      ),
      turno: vigente,
      proximo: proximo,
      dni: dni == null || '$dni'.isEmpty ? null : '$dni',
    );
  }

  /// Puestos activos de la empresa del usuario, por nombre.
  Future<List<Puesto>> puestosActivos() async {
    final empresaId = await empresaIdActual();
    final filas = await supabase
        .from('puestos')
        .select('id, nombre')
        .eq('empresa_id', empresaId)
        .eq('activo', true)
        .order('nombre', ascending: true);
    return [for (final p in filas) Puesto('${p['id']}', '${p['nombre']}')];
  }

  // ---------- Fotos ----------

  static final _urls = <String, Future<String>>{};

  /// URL firmada (1 hora) de `foto_ruta` TAL CUAL viene de la base.
  Future<String> urlFoto(String fotoRuta) => _urls.putIfAbsent(
    fotoRuta,
    () => supabase.storage
        .from(bucketGuardias)
        .createSignedUrl(fotoRuta, 3600)
        .catchError((Object e) {
          _urls.remove(fotoRuta); // que se pueda reintentar
          throw e;
        }),
  );

  /// Sube la foto a `ruta` (sin el nombre del bucket). El bucket no permite
  /// reemplazar: sin upsert. Si ya existía (409), es la nuestra de un intento
  /// anterior cuya respuesta se perdió, y se da por subida.
  Future<void> subirFoto(String ruta, Uint8List bytes) async {
    try {
      await supabase.storage
          .from(bucketGuardias)
          .uploadBinary(
            ruta,
            bytes,
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          );
    } on StorageException catch (e) {
      if (e.statusCode == '409' || e.message.contains('already exists')) {
        return;
      }
      rethrow;
    }
  }

  // ---------- Funciones del servidor ----------

  Future<String> crearGuardia({
    required String id,
    required String nombre,
    required String dni,
    required String puestoId,
    required String horaEntrada,
    required String horaSalida,
    required List<int> diasLibres,
    required String fechaInicio,
  }) async {
    final r = await supabase.rpc(
      'crear_guardia',
      params: {
        'p_id': id,
        'p_nombre': nombre,
        'p_dni': dni,
        'p_puesto_id': puestoId,
        'p_hora_entrada': horaEntrada,
        'p_hora_salida': horaSalida,
        'p_dias_libres': diasLibres,
        'p_fecha_inicio': fechaInicio,
      },
    );
    return '${r ?? id}';
  }

  Future<void> editarGuardia({
    required String guardiaId,
    required String nombre,
    String? dni,
    String? fotoRuta,
  }) => supabase.rpc(
    'editar_guardia',
    params: {
      'p_guardia_id': guardiaId,
      'p_nombre': nombre,
      'p_dni': ?dni,
      'p_foto_ruta': ?fotoRuta,
    },
  );

  Future<void> editarTurno({
    required String asignacionId,
    required String horaEntrada,
    required String horaSalida,
    required List<int> diasLibres,
  }) => supabase.rpc(
    'editar_turno',
    params: {
      'p_asignacion_id': asignacionId,
      'p_hora_entrada': horaEntrada,
      'p_hora_salida': horaSalida,
      'p_dias_libres': diasLibres,
    },
  );

  Future<String> reasignarGuardia({
    required String guardiaId,
    required String puestoId,
    required String horaEntrada,
    required String horaSalida,
    required List<int> diasLibres,
    required String desde,
  }) async {
    final r = await supabase.rpc(
      'reasignar_guardia',
      params: {
        'p_guardia_id': guardiaId,
        'p_puesto_id': puestoId,
        'p_hora_entrada': horaEntrada,
        'p_hora_salida': horaSalida,
        'p_dias_libres': diasLibres,
        'p_desde': desde,
      },
    );
    return '$r';
  }

  Future<void> darDeBaja({required String guardiaId, required String motivo}) =>
      supabase.rpc(
        'dar_de_baja_guardia',
        params: {'p_guardia_id': guardiaId, 'p_motivo': motivo},
      );

  /// Texto que va DENTRO del QR, tal cual lo devuelve el servidor.
  Future<String> generarQrCarnet(String guardiaId) async {
    final r = await supabase.rpc(
      'generar_qr_carnet',
      params: {paramGuardiaCarnet: guardiaId},
    );
    final texto = r == null ? '' : '$r';
    if (texto.isEmpty) {
      throw const PostgrestException(
        message: 'El servidor no devolvió el texto del QR.',
      );
    }
    return texto;
  }

  /// Anula el carnet vigente (el QR anterior deja de servir). Después hay que
  /// volver a llamar [generarQrCarnet] para mostrar el QR nuevo.
  Future<void> anularCarnet(String guardiaId, String motivo) => supabase.rpc(
    'anular_carnet',
    params: paramsAnularCarnet(guardiaId, motivo),
  );
}

/// Para mostrar el turno en un formulario a partir de "HH:MM:SS".
({int hora, int minuto}) partesHora(String hora) {
  final m = minutosDelDia(hora);
  return (hora: m ~/ 60, minuto: m % 60);
}

/// Parámetros de anular_carnet. El motivo debe tener al menos 5 letras
/// (misma regla que dialogo_motivo.dart); se envía sin espacios a los lados.
Map<String, dynamic> paramsAnularCarnet(String guardiaId, String motivo) {
  final error = validarMotivo(motivo);
  if (error != null) throw AvisoUsuario(error);
  return {paramGuardiaCarnet: guardiaId, 'p_motivo': motivo.trim()};
}
