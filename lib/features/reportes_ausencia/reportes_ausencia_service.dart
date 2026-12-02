// lib/features/reportes_ausencia/reportes_ausencia_service.dart
// Reportes de incapacidad y de fallecimiento de familiar (migración 011).
// - reportar_ausencia_guardia: supervisor, jefe_regional, monitoreo y
//   jefe_operaciones. La foto del documento se sube ANTES al bucket privado
//   'documentos' en <empresa_id>/<id>.jpg, con el mismo id (uuid v4) que se
//   manda en p_id.
// - reportes_ausencia_listar: supervisor y jefe_regional ven los suyos; el
//   resto, todos. Pendientes primero; por defecto los últimos 60 días.
// - resolver_reporte_ausencia: solo rrhh, con nota obligatoria.
// El servidor valida todo; sus mensajes se muestran tal cual.
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;
import 'package:uuid/uuid.dart';

import '../../core/fecha_honduras.dart';
import '../../core/supabase.dart';
import '../ausencias/ausencias_service.dart' show diaMes, diasDeAusencia;
import '../guardias/guardias_service.dart';

const tiposReporteAusencia = ['incapacidad', 'fallecimiento_familiar'];

/// Roles que pueden reportar incapacidad o fallecimiento.
bool puedeReportarAusencia(String rol) => const {
  'supervisor',
  'jefe_regional',
  'monitoreo',
  'jefe_operaciones',
}.contains(rol);

String nombreTipoReporte(String tipo) => switch (tipo) {
  'incapacidad' => 'Incapacidad',
  'fallecimiento_familiar' => 'Fallecimiento de familiar',
  _ => tipo,
};

/// Parentescos que acepta el servidor (en minúscula) y su etiqueta.
const parentescos = {
  'padre': 'Padre',
  'madre': 'Madre',
  'hijo': 'Hijo',
  'hija': 'Hija',
  'conyuge': 'Cónyuge',
  'hermano': 'Hermano',
  'hermana': 'Hermana',
  'abuelo': 'Abuelo',
  'abuela': 'Abuela',
};

String nombreParentesco(String? p) => parentescos[p] ?? (p ?? '—');

const maxDiasAtrasReporte = 45;
const maxDiasDueloReporte = 10;
const maxDiasIncapacidadReporte = 90;
const digitosIdentidad = 13;
const minNota = 5;

// ---------- Textos de reglas y avisos ----------

const avisoReportePendiente =
    'RRHH verificará este reporte. Mientras tanto el guardia no será dado de '
    'baja.';

const avisoTerceraFalta =
    'Si es la tercera falta seguida sin justificar, el sistema dará de baja '
    'al guardia. Si tiene incapacidad o fallecimiento de familiar, repórtalo '
    'antes.';

const avisoClinicaPrivada =
    'La incapacidad solo se acepta de una clínica privada con referencia '
    'médica. Si no es clínica privada, no se puede enviar este reporte.';

/// Reglas de la baja automática, para explicar en pantalla.
const reglasBajaAutomatica = [
  'A los 3 días programados seguidos de "No asistió" sin justificación ni '
      'reporte pendiente, el guardia se da de baja automáticamente.',
  'Los días libres no cortan la racha.',
  'Un reporte de incapacidad o fallecimiento pendiente evita la baja hasta '
      'que RRHH lo verifique.',
  'Si RRHH rechaza el reporte y siguen los 3 días, la baja se aplica en ese '
      'momento.',
];

// ---------- Validación del formulario ----------

class DatosReporte {
  final String tipo;
  final String clinica;
  final bool clinicaPrivada;
  final String referencia;
  final String? parentesco;
  final String fallecidoNombre;
  final String fallecidoDni;
  final String desde; // yyyy-MM-dd
  final String hasta;
  final bool tieneFoto;

  const DatosReporte({
    required this.tipo,
    this.clinica = '',
    this.clinicaPrivada = false,
    this.referencia = '',
    this.parentesco,
    this.fallecidoNombre = '',
    this.fallecidoDni = '',
    required this.desde,
    required this.hasta,
    this.tieneFoto = true,
  });
}

/// Solo dígitos, exactamente 13.
bool identidadValida(String dni) => RegExp(r'^\d{13}$').hasMatch(dni);

/// "N / 13" para el contador del número de identidad.
String contadorIdentidad(String dni) => '${dni.length} / $digitosIdentidad';

/// Errores por campo: clinica, privada, referencia, parentesco, nombre, dni,
/// fechas y foto. Vacío = se puede enviar. `hoy` es la fecha de Honduras.
Map<String, String> validarReporte(DatosReporte d, {required String hoy}) {
  final e = <String, String>{};
  if (d.tipo == 'incapacidad') {
    if (d.clinica.trim().length < 3) {
      e['clinica'] = 'Escribe el nombre de la clínica (mínimo 3 letras).';
    }
    if (!d.clinicaPrivada) e['privada'] = avisoClinicaPrivada;
    if (d.referencia.trim().length < 3) {
      e['referencia'] = 'Escribe la referencia médica (mínimo 3 caracteres).';
    }
  } else if (d.tipo == 'fallecimiento_familiar') {
    if (!parentescos.containsKey(d.parentesco)) {
      e['parentesco'] = 'Elige el parentesco.';
    }
    if (d.fallecidoNombre.trim().length < 5) {
      e['nombre'] =
          'Escribe el nombre completo del fallecido (mínimo 5 letras).';
    }
    if (!identidadValida(d.fallecidoDni)) {
      e['dni'] = 'El número de identidad debe tener exactamente 13 números.';
    }
  } else {
    e['tipo'] = 'Elige el tipo de reporte.';
  }
  final fechas = validarFechasReporte(d.tipo, d.desde, d.hasta, hoy: hoy);
  if (fechas != null) e['fechas'] = fechas;
  if (!d.tieneFoto) e['foto'] = 'Toma la foto del documento.';
  return e;
}

/// Rango: hasta no antes de desde, desde máximo 45 días atrás, duelo
/// máximo 10 días e incapacidad máximo 90.
String? validarFechasReporte(
  String tipo,
  String desde,
  String hasta, {
  required String hoy,
}) {
  if (hasta.compareTo(desde) < 0) {
    return 'La fecha "hasta" no puede ser antes de "desde".';
  }
  if (desde.compareTo(sumarDias(hoy, -maxDiasAtrasReporte)) < 0) {
    return 'La fecha "desde" puede ser de hasta $maxDiasAtrasReporte días '
        'atrás.';
  }
  final dias = diasDeAusencia(desde, hasta);
  if (tipo == 'fallecimiento_familiar' && dias > maxDiasDueloReporte) {
    return 'El duelo puede ser de máximo $maxDiasDueloReporte días.';
  }
  if (tipo == 'incapacidad' && dias > maxDiasIncapacidadReporte) {
    return 'La incapacidad puede ser de máximo $maxDiasIncapacidadReporte '
        'días.';
  }
  return null;
}

/// Nota de RRHH: mínimo 5 caracteres.
String? validarNota(String texto) => texto.trim().length < minNota
    ? 'Escribe qué verificaste (mínimo $minNota caracteres).'
    : null;

/// Ruta de la foto en el bucket 'documentos'.
String rutaDocumento(String empresaId, String reporteId) =>
    '$empresaId/$reporteId.jpg';

// ---------- Estado ----------

enum TonoEstadoReporte { azul, verde, rojo }

/// Chip de estado: azul Pendiente, verde Verificado, rojo Rechazado.
({String texto, TonoEstadoReporte tono}) chipEstadoReporte(String estado) =>
    switch (estado) {
      'verificado' => (texto: 'Verificado', tono: TonoEstadoReporte.verde),
      'rechazado' => (texto: 'Rechazado', tono: TonoEstadoReporte.rojo),
      'pendiente' => (texto: 'Pendiente', tono: TonoEstadoReporte.azul),
      _ => (texto: estado, tono: TonoEstadoReporte.azul),
    };

/// Qué pasó al resolver (texto de resolver_reporte_ausencia).
({String mensaje, bool aprobado, bool guardiaDeBaja}) resultadoResolucion(
  String r,
) => switch (r) {
  'aprobado' => (
    mensaje: 'Reporte verificado.',
    aprobado: true,
    guardiaDeBaja: false,
  ),
  'aprobado_guardia_de_baja' => (
    mensaje: 'Reporte verificado. El guardia está dado de baja.',
    aprobado: true,
    guardiaDeBaja: true,
  ),
  'rechazado' => (
    mensaje: 'Reporte rechazado.',
    aprobado: false,
    guardiaDeBaja: false,
  ),
  'rechazado_guardia_de_baja' => (
    mensaje: 'Reporte rechazado. El guardia está dado de baja.',
    aprobado: false,
    guardiaDeBaja: true,
  ),
  _ => (mensaje: r, aprobado: false, guardiaDeBaja: false),
};

// ---------- Modelo ----------

class ReporteAusencia {
  final String id;
  final String guardiaId;
  final String codigoCarnet;
  final String nombre;
  final String puestoNombre;
  final String tipo;
  final String desde;
  final String hasta;
  final String? clinica;
  final bool? clinicaPrivada;
  final String? referenciaMedica;
  final String? parentesco;
  final String? fallecidoNombre;
  final String? fallecidoDni;
  final String? documentoRuta;
  final String? detalle;
  final String reportadoPorNombre;
  final DateTime? creadoEn;
  final String estado;
  final String? notaResolucion;
  final DateTime? resueltoEn;

  const ReporteAusencia({
    required this.id,
    required this.guardiaId,
    required this.codigoCarnet,
    required this.nombre,
    required this.puestoNombre,
    required this.tipo,
    required this.desde,
    required this.hasta,
    this.clinica,
    this.clinicaPrivada,
    this.referenciaMedica,
    this.parentesco,
    this.fallecidoNombre,
    this.fallecidoDni,
    this.documentoRuta,
    this.detalle,
    this.reportadoPorNombre = '',
    this.creadoEn,
    required this.estado,
    this.notaResolucion,
    this.resueltoEn,
  });

  factory ReporteAusencia.desdeFila(Map<String, dynamic> f) => ReporteAusencia(
    id: '${f['id']}',
    guardiaId: '${f['guardia_id']}',
    codigoCarnet: '${f['codigo_carnet'] ?? ''}',
    nombre: '${f['nombre_completo'] ?? '(nombre no disponible)'}',
    puestoNombre: _textoONulo(f['puesto_nombre']) ?? 'Sin puesto',
    tipo: '${f['tipo'] ?? ''}',
    desde: _fecha(f['desde']),
    hasta: _fecha(f['hasta']),
    clinica: _textoONulo(f['clinica']),
    clinicaPrivada: f['clinica_privada'] is bool
        ? f['clinica_privada'] as bool
        : null,
    referenciaMedica: _textoONulo(f['referencia_medica']),
    parentesco: _textoONulo(f['parentesco']),
    fallecidoNombre: _textoONulo(f['fallecido_nombre']),
    fallecidoDni: _textoONulo(f['fallecido_dni']),
    documentoRuta: _textoONulo(f['documento_ruta']),
    detalle: _textoONulo(f['detalle']),
    reportadoPorNombre: _textoONulo(f['reportado_por_nombre']) ?? '—',
    creadoEn: DateTime.tryParse('${f['creado_en']}')?.toUtc(),
    estado: '${f['estado'] ?? 'pendiente'}',
    notaResolucion: _textoONulo(f['nota_resolucion']),
    resueltoEn: DateTime.tryParse('${f['resuelto_en']}')?.toUtc(),
  );

  bool get pendiente => estado == 'pendiente';
  int get dias => diasDeAusencia(desde, hasta);

  String get rango => desde == hasta
      ? fechaCorta(desde)
      : '${fechaCorta(desde)} al ${fechaCorta(hasta)}';

  /// "Hasta 05/12" corto para listas.
  String get hastaCorto => 'hasta ${diaMes(hasta)}';
}

/// Pendientes primero; dentro de cada grupo, el más nuevo arriba.
List<ReporteAusencia> ordenarReportes(List<ReporteAusencia> l) =>
    [...l]..sort((a, b) {
      if (a.pendiente != b.pendiente) return a.pendiente ? -1 : 1;
      final ca = a.creadoEn, cb = b.creadoEn;
      if (ca == null || cb == null) return a.nombre.compareTo(b.nombre);
      return cb.compareTo(ca);
    });

// ---------- Servicio ----------

class ReportesAusenciaService {
  const ReportesAusenciaService();

  /// Id nuevo (uuid v4) para el reporte y su foto.
  String nuevoId() => const Uuid().v4();

  /// Sube la foto a 'documentos' y devuelve la ruta.
  Future<String> subirDocumento(String reporteId, Uint8List bytes) async {
    final empresa = await const GuardiasService().empresaIdActual();
    final ruta = rutaDocumento(empresa, reporteId);
    await supabase.storage
        .from('documentos')
        .uploadBinary(
          ruta,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'),
        );
    return ruta;
  }

  Future<String> reportar({
    required String id,
    required String guardiaId,
    required DatosReporte d,
    required String? documentoRuta,
    String? detalle,
  }) async {
    final inc = d.tipo == 'incapacidad';
    final det = detalle?.trim() ?? '';
    final r = await supabase.rpc(
      'reportar_ausencia_guardia',
      params: {
        'p_id': id,
        'p_guardia_id': guardiaId,
        'p_tipo': d.tipo,
        'p_desde': d.desde,
        'p_hasta': d.hasta,
        'p_clinica': inc ? d.clinica.trim() : null,
        'p_clinica_privada': inc ? d.clinicaPrivada : null,
        'p_referencia_medica': inc ? d.referencia.trim() : null,
        'p_parentesco': inc ? null : d.parentesco,
        'p_fallecido_nombre': inc ? null : d.fallecidoNombre.trim(),
        'p_fallecido_dni': inc ? null : d.fallecidoDni,
        'p_documento_ruta': documentoRuta,
        'p_detalle': det.isEmpty ? null : det,
      },
    );
    return '$r';
  }

  Future<List<ReporteAusencia>> listar({String? estado}) async {
    final filas = await supabase.rpc(
      'reportes_ausencia_listar',
      params: {'p_estado': ?estado},
    );
    return ordenarReportes([
      for (final f in filas as List)
        ReporteAusencia.desdeFila(Map<String, dynamic>.from(f as Map)),
    ]);
  }

  Future<int> pendientes() async => (await listar(estado: 'pendiente')).length;

  /// Devuelve 'aprobado', 'aprobado_guardia_de_baja', 'rechazado' o
  /// 'rechazado_guardia_de_baja'.
  Future<String> resolver(
    String reporteId, {
    required bool aprobar,
    required String nota,
  }) async {
    final r = await supabase.rpc(
      'resolver_reporte_ausencia',
      params: {
        'p_reporte_id': reporteId,
        'p_aprobar': aprobar,
        'p_nota': nota.trim(),
      },
    );
    return '$r';
  }

  /// URL firmada por 10 minutos de la foto del documento.
  Future<String> urlDocumento(String ruta) =>
      supabase.storage.from('documentos').createSignedUrl(ruta, 600);
}

String _fecha(Object? v) {
  final s = '${v ?? ''}';
  return s.length >= 10 ? s.substring(0, 10) : s;
}

String? _textoONulo(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}
