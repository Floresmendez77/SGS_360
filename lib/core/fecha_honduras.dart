// lib/core/fecha_honduras.dart
// Honduras está en UTC-6 todo el año (sin horario de verano).
// Estas funciones solo sirven para MOSTRAR y FILTRAR; la hora oficial la
// pone siempre el servidor.

const _desfase = Duration(hours: 6);

/// Convierte un instante a la hora local de Honduras.
/// Devuelve un DateTime "de pared" (sus campos year/hour/... son los de Honduras).
DateTime aHoraHonduras(DateTime instante) =>
    instante.toUtc().subtract(_desfase);

/// Fecha de hoy en Honduras, formato yyyy-MM-dd.
String hoyHonduras([DateTime? ahora]) {
  final t = aHoraHonduras(ahora ?? DateTime.now());
  return '${t.year}-${_dos(t.month)}-${_dos(t.day)}';
}

/// Inicio (incluido) y fin (excluido) del día de Honduras en UTC, en formato
/// ISO-8601, para filtrar columnas timestamptz.
({String desde, String hasta}) rangoUtcDeHoy([DateTime? ahora]) {
  final t = aHoraHonduras(ahora ?? DateTime.now());
  final inicio = DateTime.utc(t.year, t.month, t.day).add(_desfase);
  final fin = inicio.add(const Duration(days: 1));
  return (desde: inicio.toIso8601String(), hasta: fin.toIso8601String());
}

/// Hora de Honduras en formato HH:mm a partir de un instante.
String horaHonduras(DateTime instante) {
  final t = aHoraHonduras(instante);
  return '${_dos(t.hour)}:${_dos(t.minute)}';
}

String _dos(int n) => n.toString().padLeft(2, '0');
