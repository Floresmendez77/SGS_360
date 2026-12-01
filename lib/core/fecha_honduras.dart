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

/// "HH:mm" si el instante es del día de hoy en Honduras; si no, "dd/MM HH:mm".
String momentoHonduras(DateTime instante, [DateTime? ahora]) {
  final t = aHoraHonduras(instante);
  final hora = '${_dos(t.hour)}:${_dos(t.minute)}';
  final hoy = aHoraHonduras(ahora ?? DateTime.now());
  final mismoDia =
      t.year == hoy.year && t.month == hoy.month && t.day == hoy.day;
  return mismoDia ? hora : '${_dos(t.day)}/${_dos(t.month)} $hora';
}

/// Suma (o resta, con negativo) días a una fecha "yyyy-MM-dd".
String sumarDias(String fecha, int dias) {
  final d = DateTime.parse(fecha);
  return textoDeFecha(DateTime.utc(d.year, d.month, d.day + dias));
}

/// Fecha "yyyy-MM-dd" a partir de los campos año/mes/día de un DateTime
/// (por ejemplo, el que devuelve el selector de fecha).
String textoDeFecha(DateTime d) => '${d.year}-${_dos(d.month)}-${_dos(d.day)}';

/// "yyyy-MM-dd" → "dd/MM/yyyy" para mostrar.
String fechaCorta(String fecha) {
  final p = fecha.split('-');
  return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : fecha;
}

/// Día de la semana en Honduras: 1 = lunes ... 7 = domingo.
int diaSemanaHonduras([DateTime? ahora]) =>
    aHoraHonduras(ahora ?? DateTime.now()).weekday;

/// Recorta una hora de la base ("HH:mm:ss") a "HH:mm".
String horaCorta(String hora) => hora.length >= 5 ? hora.substring(0, 5) : hora;

/// Minutos desde la medianoche de un texto "HH:mm" o "HH:mm:ss".
int minutosDelDia(String hora) {
  final partes = hora.split(':');
  final h = int.tryParse(partes[0]) ?? 0;
  final m = partes.length > 1 ? int.tryParse(partes[1]) ?? 0 : 0;
  return h * 60 + m;
}

/// Indica si `ahora` (en hora de Honduras) cae dentro del turno.
/// Si la entrada es menor que la salida, es un turno del mismo día; si no,
/// el turno cruza la medianoche. SOLO para mostrar: el servidor valida.
bool estaEnTurno(String entrada, String salida, [DateTime? ahora]) {
  final t = aHoraHonduras(ahora ?? DateTime.now());
  final m = t.hour * 60 + t.minute;
  final e = minutosDelDia(entrada);
  final s = minutosDelDia(salida);
  if (e < s) return m >= e && m < s;
  return m >= e || m < s;
}

String _dos(int n) => n.toString().padLeft(2, '0');
