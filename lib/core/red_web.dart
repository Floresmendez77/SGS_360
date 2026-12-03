// lib/core/red_web.dart
// Errores de conexión en el navegador: el cliente http lanza
// ClientException ("Failed to fetch") cuando no hay red.
bool esErrorDeRedPlataforma(Object error) {
  final t = error.toString();
  return t.contains('ClientException') ||
      t.contains('Failed to fetch') ||
      t.contains('XMLHttpRequest error');
}
