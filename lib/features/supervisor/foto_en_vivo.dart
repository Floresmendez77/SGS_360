// lib/features/supervisor/foto_en_vivo.dart
// Toma una foto SOLO con la cámara (nunca galería), comprimida para que pese
// menos de 3 MB. Se usa en el pase de lista y en las novedades.
// En la web (personal de oficina, Paso 17) no hay cámara en vivo: se elige
// una foto JPG del computador.
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart' show IconData, Icons;

import '../../core/errores.dart';

const _maxBytesFoto = 3 * 1024 * 1024;

/// Ícono y texto del botón de foto según la plataforma.
IconData get iconoBotonFoto => kIsWeb ? Icons.upload_file : Icons.photo_camera;

String textoBotonFoto({bool repetir = false, bool? web}) {
  if (web ?? kIsWeb) return repetir ? 'Elegir otra foto' : 'Elegir foto (JPG)';
  return repetir ? 'Repetir foto' : 'Tomar foto';
}

/// Devuelve los bytes JPEG de la foto, o null si el usuario cancela.
/// Lanza [AvisoUsuario] si no se puede abrir la cámara o pesa demasiado.
Future<Uint8List?> tomarFotoEnVivo() async {
  if (kIsWeb) return _elegirFotoWeb();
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

/// Web: elegir una foto JPG (bytes, sin rutas de disco).
Future<Uint8List?> _elegirFotoWeb() async {
  final f = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: const ['jpg', 'jpeg'],
  );
  if (f == null) return null;
  final nombre = f.name.toLowerCase();
  if (!nombre.endsWith('.jpg') && !nombre.endsWith('.jpeg')) {
    throw const AvisoUsuario('Elige una foto en formato JPG.');
  }
  final bytes = await f.readAsBytes();
  if (bytes.length >= _maxBytesFoto) {
    throw const AvisoUsuario(
      'La foto pesa demasiado (más de 3 MB). Elige una más liviana.',
    );
  }
  return bytes;
}
