// lib/features/guardias/guardias_logica.dart
// Reglas puras del alta/edición de guardias (sin Flutter ni Supabase), para
// poder probarlas. El servidor vuelve a validar todo; esto solo ayuda a
// llenar bien el formulario.
import '../../core/fecha_honduras.dart';

/// Días libres: 1 = lunes ... 7 = domingo.
const letrasDias = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
const nombresDias = [
  'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo', //
];

/// Rango permitido para la fecha de inicio del alta (y de un cambio de puesto).
const diasAtrasInicio = 7;
const diasAdelanteInicio = 60;

// ---------- DNI ----------

/// Quita guiones y espacios: "0801-1990-12345" → "0801199012345".
String normalizarDni(String texto) => texto.replaceAll(RegExp(r'[\s-]'), '');

/// DNI hondureño: 13 dígitos (se aceptan guiones y espacios al escribirlo).
String? validarDni(String texto) {
  final dni = normalizarDni(texto);
  if (dni.isEmpty) return 'Escribe el DNI.';
  if (!RegExp(r'^\d+$').hasMatch(dni)) {
    return 'El DNI solo puede tener números y guiones.';
  }
  if (dni.length != 13) return 'El DNI debe tener 13 dígitos.';
  return null;
}

/// "0801199012345" → "0801-1990-12345" (solo para mostrar a quien puede verlo).
String dniConGuiones(String dni) => dni.length == 13
    ? '${dni.substring(0, 4)}-${dni.substring(4, 8)}-${dni.substring(8)}'
    : dni;

// ---------- Nombre ----------

/// Quita espacios repetidos y a los lados.
String limpiarNombre(String texto) =>
    texto.trim().replaceAll(RegExp(r'\s+'), ' ');

/// Nombre completo: al menos nombre y apellido, máximo 120 caracteres.
String? validarNombre(String texto) {
  final n = limpiarNombre(texto);
  if (n.isEmpty) return 'Escribe el nombre completo.';
  if (n.length > 120) return 'El nombre es demasiado largo (máx. 120).';
  if (RegExp(r'\d').hasMatch(n)) return 'El nombre no puede tener números.';
  if (n.split(' ').length < 2) return 'Escribe nombre y apellido.';
  return null;
}

// ---------- Turno ----------

/// Hora para la base: "HH:MM:SS".
String horaBase(int hora, int minuto) =>
    '${hora.toString().padLeft(2, '0')}:${minuto.toString().padLeft(2, '0')}:00';

/// Entrada y salida obligatorias y distintas. Un turno que cruza la
/// medianoche (18:00 a 06:00) es válido.
String? validarHoras(String? entrada, String? salida) {
  if (entrada == null || entrada.isEmpty) return 'Elige la hora de entrada.';
  if (salida == null || salida.isEmpty) return 'Elige la hora de salida.';
  if (minutosDelDia(entrada) == minutosDelDia(salida)) {
    return 'La hora de entrada y la de salida deben ser distintas.';
  }
  return null;
}

/// Días libres: números del 1 al 7, sin repetir, y al menos un día de trabajo.
String? validarDiasLibres(Iterable<int> dias) {
  final lista = dias.toList();
  if (lista.any((d) => d < 1 || d > 7)) return 'Día libre no válido.';
  if (lista.toSet().length != lista.length) return 'Hay días repetidos.';
  if (lista.length >= 7) return 'Debe trabajar al menos un día.';
  return null;
}

/// Ordenados y sin repetir, listos para enviar como int[].
List<int> diasLibresParaEnviar(Iterable<int> dias) =>
    (dias.toSet().toList()..sort());

/// "sábado y domingo", "Ninguno".
String textoDiasLibres(Iterable<int> dias) {
  final nombres = [
    for (final d in diasLibresParaEnviar(dias))
      if (d >= 1 && d <= 7) nombresDias[d - 1],
  ];
  if (nombres.isEmpty) return 'Ninguno';
  if (nombres.length == 1) return nombres.first;
  return '${nombres.sublist(0, nombres.length - 1).join(', ')} y '
      '${nombres.last}';
}

/// Fecha "yyyy-MM-dd" entre 7 días atrás y 60 días adelante de `hoy`
/// (hoy de Honduras).
String? validarFechaInicio(String fecha, String hoy) {
  if (fecha.compareTo(sumarDias(hoy, -diasAtrasInicio)) < 0) {
    return 'La fecha no puede ser de hace más de $diasAtrasInicio días.';
  }
  if (fecha.compareTo(sumarDias(hoy, diasAdelanteInicio)) > 0) {
    return 'La fecha no puede pasar de $diasAdelanteInicio días adelante.';
  }
  return null;
}

/// Todo el formulario de "Nuevo guardia". Devuelve los errores por campo
/// (vacío = todo bien).
Map<String, String> validarNuevoGuardia({
  required String nombre,
  required String dni,
  required String? puestoId,
  required String? entrada,
  required String? salida,
  required Iterable<int> diasLibres,
  required String fechaInicio,
  required String hoy,
  required bool tieneFoto,
}) {
  final errores = <String, String>{};
  void poner(String campo, String? error) {
    if (error != null) errores[campo] = error;
  }

  poner('nombre', validarNombre(nombre));
  poner('dni', validarDni(dni));
  poner('puesto', puestoId == null ? 'Elige el puesto.' : null);
  poner('horas', validarHoras(entrada, salida));
  poner('dias', validarDiasLibres(diasLibres));
  poner('fecha', validarFechaInicio(fechaInicio, hoy));
  poner('foto', tieneFoto ? null : 'Toma la foto del guardia.');
  return errores;
}

// ---------- Foto ----------

/// Ruta de la foto del alta dentro del bucket "guardias" (sin el nombre del
/// bucket): `<empresa_id>/<guardia_id>.jpg`.
String rutaFotoAlta({required String empresaId, required String guardiaId}) =>
    '$empresaId/$guardiaId.jpg';

/// Sufijo para una foto nueva: "v" + fecha y hora de Honduras con
/// milisegundos (18 caracteres, minúsculas/números, distinto en cada cambio).
String sufijoFotoNueva(DateTime instante) {
  final t = aHoraHonduras(instante);
  String dos(int n) => n.toString().padLeft(2, '0');
  return 'v${t.year}${dos(t.month)}${dos(t.day)}'
      '${dos(t.hour)}${dos(t.minute)}${dos(t.second)}'
      '${t.millisecond.toString().padLeft(3, '0')}';
}

/// El sufijo solo puede tener letras minúsculas o números, de 1 a 20.
bool sufijoValido(String sufijo) =>
    RegExp(r'^[a-z0-9]{1,20}$').hasMatch(sufijo);

/// Ruta de una foto nueva: `<empresa_id>/<guardia_id>-<sufijo>.jpg`.
String rutaFotoNueva({
  required String empresaId,
  required String guardiaId,
  required String sufijo,
}) {
  if (!sufijoValido(sufijo)) {
    throw ArgumentError.value(sufijo, 'sufijo', 'minúsculas/números, 1 a 20');
  }
  return '$empresaId/$guardiaId-$sufijo.jpg';
}

/// ¿Hay foto guardada? (ruta vacía o el marcador "pendiente.jpg" = no).
bool hayFoto(String? ruta) =>
    ruta != null && ruta.isNotEmpty && ruta != 'pendiente.jpg';
