// lib/core/errores.dart
// Convierte un error en un texto para mostrar al usuario.
// Si viene del servidor (PostgrestException), se muestra su mensaje TAL CUAL.
import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'red_io.dart' if (dart.library.js_interop) 'red_web.dart';

/// Error con un mensaje ya listo para mostrar (validaciones de la app).
class AvisoUsuario implements Exception {
  final String mensaje;
  const AvisoUsuario(this.mensaje);

  @override
  String toString() => mensaje;
}

String mensajeDeError(Object error) {
  if (error is PostgrestException) {
    return traducirErrorBase(error.code, error.message, '${error.details}');
  }
  if (error is StorageException) {
    if (error.statusCode == '409') return 'Esa foto ya estaba subida.';
    if (error.statusCode == '413') return 'La foto pesa demasiado.';
    return error.message;
  }
  if (error is AvisoUsuario) return error.mensaje;
  if (error is TimeoutException || esErrorDeRedPlataforma(error)) {
    return 'No se pudo conectar. Revisa tu internet e intenta de nuevo.';
  }
  return 'Ocurrió un error inesperado. Intenta de nuevo.';
}

/// Los mensajes propios del servidor (RAISE EXCEPTION en español) pasan tal
/// cual. Solo se traducen los errores técnicos de Postgres en inglés.
String traducirErrorBase(String? codigo, String mensaje, [String? detalles]) {
  final todo = '$mensaje ${detalles ?? ''}'.toLowerCase();
  switch (codigo) {
    case '23505': // unique_violation
      if (todo.contains('dni')) return 'Ya existe un guardia con ese DNI.';
      if (todo.contains('codigo_carnet')) {
        return 'Ya existe un guardia con ese código de carnet.';
      }
      return 'Ese registro ya existe.';
    case '23514': // check_violation
      if (todo.contains('dni')) return 'El DNI debe tener 13 dígitos.';
      if (todo.contains('motivo')) {
        return 'El motivo debe tener al menos 5 letras.';
      }
      if (todo.contains('dotacion')) {
        return 'La dotación debe estar entre 0 y 500.';
      }
      if (todo.contains('tipo')) {
        return 'El tipo de llamado no es válido (verbal o escrito).';
      }
      return 'Algún dato no cumple las reglas. Revisa el formulario.';
    case '23502': // not_null_violation
      return 'Falta un dato obligatorio.';
    case '23503': // foreign_key_violation
      return 'El guardia, el puesto o la asistencia ya no existe.';
    case '42883': // undefined_function
    case 'PGRST202': // función no encontrada (PostgREST)
      return 'El servidor todavía no tiene esta función. '
          'Avisa al administrador.';
    case 'PGRST203': // dos versiones de la misma función
      return 'El servidor tiene dos versiones de esta función. '
          'Avisa al administrador.';
    case '22003': // numeric_value_out_of_range
      return 'Algún número está fuera del rango permitido.';
    case '22008': // datetime_field_overflow
      return 'La fecha o la hora no es válida.';
    case '22P02': // invalid_text_representation
    case '22007': // invalid_datetime_format
      return 'Algún dato tiene un formato no válido.';
    case '42501': // insufficient_privilege
      if (mensaje.toLowerCase().startsWith('permission denied')) {
        return 'No tienes permiso para hacer esto.';
      }
  }
  return mensaje;
}
