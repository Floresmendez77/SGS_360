// lib/features/expedientes/expedientes_service.dart
// Expedientes de guardias y alertas de documentos (migración 013). Todo por
// funciones del servidor (supabase.rpc); los archivos van al bucket privado
// 'expedientes' y se ven con URL firmada.
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../core/errores.dart';
import '../../core/supabase.dart';
import '../guardias/guardias_service.dart';
import 'expedientes_modelos.dart';

class ExpedientesService {
  const ExpedientesService();

  // ---------- Catálogo ----------

  Future<List<TipoDocumento>> tipos({bool incluirInactivos = false}) async {
    final filas = await supabase.rpc(
      'tipos_documento_listar',
      params: {'p_incluir_inactivos': incluirInactivos},
    );
    return [
      for (final f in filas as List)
        TipoDocumento.desdeFila(Map<String, dynamic>.from(f as Map)),
    ]..sort((a, b) {
      final c = a.orden.compareTo(b.orden);
      return c != 0 ? c : a.nombre.compareTo(b.nombre);
    });
  }

  Future<void> crearTipo({
    required String nombre,
    int? vigenciaMeses,
    bool obligatorio = true,
  }) async {
    await supabase.rpc(
      'crear_tipo_documento',
      params: {
        'p_nombre': nombre.trim(),
        'p_vigencia_meses': vigenciaMeses,
        'p_obligatorio': obligatorio,
      },
    );
  }

  Future<void> editarTipo({
    required String id,
    required String nombre,
    int? vigenciaMeses,
    required bool obligatorio,
    required bool activo,
  }) async {
    await supabase.rpc(
      'editar_tipo_documento',
      params: {
        'p_id': id,
        'p_nombre': nombre.trim(),
        'p_vigencia_meses': vigenciaMeses,
        'p_obligatorio': obligatorio,
        'p_activo': activo,
      },
    );
  }

  // ---------- Expediente ----------

  Future<Expediente> obtener(String guardiaId) async {
    final j = await supabase.rpc(
      'expediente_obtener',
      params: {'p_guardia_id': guardiaId},
    );
    return Expediente.desdeJson(Map<String, dynamic>.from(j as Map));
  }

  Future<void> guardar(String guardiaId, DatosExpediente datos) async {
    await supabase.rpc(
      'guardar_expediente',
      params: datos.aParametros(guardiaId),
    );
  }

  Future<List<ResumenExpediente>> listar({
    String? buscar,
    bool soloPendientes = false,
  }) async {
    final b = buscar?.trim() ?? '';
    final filas = await supabase.rpc(
      'expedientes_listar',
      params: {
        'p_buscar': b.isEmpty ? null : b,
        'p_solo_pendientes': soloPendientes,
      },
    );
    return [
      for (final f in filas as List)
        ResumenExpediente.desdeFila(Map<String, dynamic>.from(f as Map)),
    ];
  }

  Future<List<AlertaDocumento>> alertas({String? regionId}) async {
    final filas = await supabase.rpc(
      'documentos_alertas',
      params: {'p_region_id': regionId},
    );
    return [
      for (final f in filas as List)
        AlertaDocumento.desdeFila(Map<String, dynamic>.from(f as Map)),
    ];
  }

  // ---------- Documentos ----------

  /// Sube el archivo (si hay) y registra el documento. Devuelve la fecha de
  /// vencimiento que calcula el servidor (o null).
  Future<String?> registrarDocumento({
    required String guardiaId,
    required DocumentoExpediente documento,
    String? fechaEmision,
    ArchivoElegido? archivo,
  }) async {
    String? ruta;
    if (archivo != null) {
      final error = validarArchivo(archivo.nombre, archivo.bytes.length);
      if (error != null) throw AvisoUsuario(error);
      final ext = extensionArchivo(archivo.nombre)!;
      final empresaId = await const GuardiasService().empresaIdActual();
      ruta = rutaDocumento(
        empresaId: empresaId,
        guardiaId: guardiaId,
        codigoTipo: documento.codigo,
        uuid: const Uuid().v4(),
        ext: ext,
      );
      try {
        await supabase.storage
            .from(bucketExpedientes)
            .uploadBinary(
              ruta,
              archivo.bytes,
              fileOptions: FileOptions(contentType: tipoContenido(ext)),
            );
      } on StorageException catch (e) {
        if (e.statusCode == '413') {
          throw const AvisoUsuario('El archivo pesa más de 5 MB.');
        }
        rethrow;
      }
    }
    final v = await supabase.rpc(
      'registrar_documento',
      params: {
        'p_guardia_id': guardiaId,
        'p_tipo_id': documento.tipoId,
        'p_fecha_emision': fechaEmision,
        // Si no se adjunta archivo nuevo, se conserva el que ya tenía.
        'p_archivo_ruta': ruta ?? documento.archivoRuta,
      },
    );
    final s = v?.toString() ?? '';
    return s.length >= 10 ? s.substring(0, 10) : null;
  }

  Future<void> quitarDocumento(String guardiaId, String tipoId) async {
    await supabase.rpc(
      'quitar_documento',
      params: {'p_guardia_id': guardiaId, 'p_tipo_id': tipoId},
    );
  }

  /// Abre el archivo con una URL firmada de 10 minutos.
  Future<void> abrirArchivo(String ruta) async {
    final url = await supabase.storage
        .from(bucketExpedientes)
        .createSignedUrl(ruta, 600);
    await abrirEnlace(url);
  }
}

/// Archivo elegido en memoria (PDF o foto).
class ArchivoElegido {
  final String nombre;
  final Uint8List bytes;

  const ArchivoElegido(this.nombre, this.bytes);
}

/// Abre un enlace en la app externa (WhatsApp, correo, visor de PDF…).
Future<void> abrirEnlace(String enlace) async {
  final ok = await launchUrl(
    Uri.parse(enlace),
    mode: LaunchMode.externalApplication,
  );
  if (!ok) {
    throw const AvisoUsuario('No se encontró una app para abrir esto.');
  }
}
