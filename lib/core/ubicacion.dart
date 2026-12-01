// lib/core/ubicacion.dart
// Obtiene la ubicación GPS actual con mensajes claros en español.
// Se usa al registrar la llegada y al terminar la visita. La app NO valida
// distancias: solo manda la ubicación y el servidor decide.
import 'dart:async';

import 'package:geolocator/geolocator.dart';

import 'errores.dart';

/// Devuelve la posición actual. `para` completa el mensaje de permiso
/// negado, por ejemplo: 'registrar la llegada'.
/// Lanza [AvisoUsuario] si el GPS está apagado, falta permiso, se agota el
/// tiempo o se detecta ubicación falsa.
Future<Position> obtenerPosicion({required String para}) async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw const AvisoUsuario('Activa el GPS (ubicación) del celular.');
  }
  var permiso = await Geolocator.checkPermission();
  if (permiso == LocationPermission.denied) {
    permiso = await Geolocator.requestPermission();
  }
  if (permiso == LocationPermission.denied) {
    throw AvisoUsuario('Sin permiso de ubicación no se puede $para.');
  }
  if (permiso == LocationPermission.deniedForever) {
    throw const AvisoUsuario(
      'El permiso de ubicación está bloqueado. Actívalo en Ajustes del celular.',
    );
  }
  final Position pos;
  try {
    pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 25),
      ),
    );
  } on TimeoutException {
    throw const AvisoUsuario(
      'No se pudo obtener la ubicación a tiempo. Sal a un lugar abierto e '
      'intenta de nuevo.',
    );
  }
  if (pos.isMocked) throw const AvisoUsuario('Se detectó ubicación falsa');
  return pos;
}
