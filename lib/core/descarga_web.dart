// lib/core/descarga_web.dart
// Descarga un archivo en el navegador: Blob + enlace <a download>.
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

void descargarEnNavegador(Uint8List bytes, String nombre, String mime) {
  final blob = web.Blob(
    <JSAny>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: mime),
  );
  final url = web.URL.createObjectURL(blob);
  final a = web.HTMLAnchorElement()
    ..href = url
    ..download = nombre
    ..style.display = 'none';
  web.document.body?.append(a);
  a.click();
  a.remove();
  // Se libera después, para no cortar la descarga en algunos navegadores.
  Future<void>.delayed(
    const Duration(seconds: 30),
    () => web.URL.revokeObjectURL(url),
  );
}
