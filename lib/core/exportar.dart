// lib/core/exportar.dart
// Exportar archivos (Excel, PDF, PNG) y compartir textos.
// - Web: el archivo se DESCARGA en el navegador (bytes → Blob → descarga);
//   los textos se abren en WhatsApp Web.
// - Celular: se comparte con share_plus, igual que antes.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'descarga_stub.dart' if (dart.library.js_interop) 'descarga_web.dart';
import 'errores.dart';

enum RutaExportacion { descarga, compartir }

/// Cómo sale un archivo exportado en esta plataforma.
RutaExportacion rutaExportacion({bool? web}) =>
    (web ?? kIsWeb) ? RutaExportacion.descarga : RutaExportacion.compartir;

const mimeExcel =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
const mimePdf = 'application/pdf';
const mimePng = 'image/png';

/// Texto del aviso que se muestra después de exportar.
String textoExportado(String nombre, {bool? web}) =>
    rutaExportacion(web: web) == RutaExportacion.descarga
    ? 'Descargando $nombre…'
    : '';

/// Descarga (web) o comparte (celular) un archivo generado en memoria.
Future<void> exportarArchivo({
  required List<int> bytes,
  required String nombre,
  required String mime,
  String? asunto,
}) async {
  final datos = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
  if (rutaExportacion() == RutaExportacion.descarga) {
    descargarEnNavegador(datos, nombre, mime);
    return;
  }
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(datos, mimeType: mime, name: nombre)],
      fileNameOverrides: [nombre],
      subject: asunto,
    ),
  );
}

/// Comparte un texto: en web abre WhatsApp (Web o la app) con el mensaje;
/// en el celular, la hoja de compartir de siempre.
Future<void> compartirTexto(String texto, {String? asunto}) async {
  if (kIsWeb) {
    final ok = await launchUrl(
      Uri.parse('https://wa.me/?text=${Uri.encodeComponent(texto)}'),
      mode: LaunchMode.externalApplication,
    );
    if (!ok) throw const AvisoUsuario('No se pudo abrir WhatsApp.');
    return;
  }
  await SharePlus.instance.share(ShareParams(text: texto, subject: asunto));
}
