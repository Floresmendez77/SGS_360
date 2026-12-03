// lib/core/descarga_stub.dart
// Fuera del navegador no se descarga: se comparte (ver exportar.dart).
import 'dart:typed_data';

void descargarEnNavegador(Uint8List bytes, String nombre, String mime) {
  throw UnsupportedError('La descarga directa solo existe en la web.');
}
