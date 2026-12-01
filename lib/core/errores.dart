// lib/core/errores.dart
// Convierte un error en un texto para mostrar al usuario.
// Si viene del servidor (PostgrestException), se muestra su mensaje TAL CUAL.
import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Error con un mensaje ya listo para mostrar (validaciones de la app).
class AvisoUsuario implements Exception {
  final String mensaje;
  const AvisoUsuario(this.mensaje);

  @override
  String toString() => mensaje;
}

String mensajeDeError(Object error) {
  if (error is PostgrestException) return error.message;
  if (error is StorageException) return error.message;
  if (error is AvisoUsuario) return error.mensaje;
  if (error is SocketException || error is TimeoutException) {
    return 'No se pudo conectar. Revisa tu internet e intenta de nuevo.';
  }
  return 'Ocurrió un error inesperado. Intenta de nuevo.';
}
