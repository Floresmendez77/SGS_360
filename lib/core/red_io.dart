// lib/core/red_io.dart
// Errores de conexión en el celular (dart:io).
import 'dart:io';

bool esErrorDeRedPlataforma(Object error) =>
    error is SocketException || error is HttpException;
