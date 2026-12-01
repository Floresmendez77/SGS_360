// lib/features/supervisor/foto_en_vivo.dart
// Toma una foto SOLO con la cámara (nunca galería), comprimida para que pese
// menos de 3 MB. Se usa en el pase de lista y en las novedades.
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/errores.dart';

const _maxBytesFoto = 3 * 1024 * 1024;

/// Devuelve los bytes JPEG de la foto, o null si el usuario cancela.
/// Lanza [AvisoUsuario] si no se puede abrir la cámara o pesa demasiado.
Future<Uint8List?> tomarFotoEnVivo() async {
  final XFile? archivo;
  try {
    archivo = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 1280,
      imageQuality: 70,
    );
  } on PlatformException {
    throw const AvisoUsuario(
      'No se pudo abrir la cámara. Revisa el permiso de cámara en Ajustes '
      'del celular.',
    );
  }
  if (archivo == null) return null;
  final bytes = await archivo.readAsBytes();
  if (bytes.length >= _maxBytesFoto) {
    throw const AvisoUsuario(
      'La foto pesa demasiado (más de 3 MB). Tómala de nuevo.',
    );
  }
  return bytes;
}
