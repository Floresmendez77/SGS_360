// lib/features/faltas/faltas_service.dart
// Faltantes del día y faltas del período (migración 009).
// - faltantes_por_puesto(p_fecha): por puesto, con el mensaje ya armado
//   ("En el puesto X faltan N guardias"). Sin nombres de guardias. La fecha
//   no puede ser futura.
// - faltas_periodo(p_desde, p_hasta): guardias con días de descuento > 0
//   (cálculo de la planilla sin salarios). Máximo 31 días.
// Las fechas salen de fecha_honduras.dart.
import '../../core/fecha_honduras.dart';
import '../../core/supabase.dart';

const maxDiasFaltasPeriodo = 31;

// ---------- Modelos ----------

class Faltante {
  final String puestoId;
  final String puestoNombre;
  final String? regionId;
  final String? regionNombre;
  final int programados;
  final int faltan;
  final String mensaje;

  const Faltante({
    required this.puestoId,
    required this.puestoNombre,
    required this.regionId,
    required this.regionNombre,
    required this.programados,
    required this.faltan,
    required this.mensaje,
  });

  factory Faltante.desdeFila(Map<String, dynamic> f) => Faltante(
    puestoId: '${f['puesto_id']}',
    puestoNombre: '${f['puesto_nombre'] ?? 'Puesto sin nombre'}',
    regionId: _textoONulo(f['region_id']),
    regionNombre: _textoONulo(f['region_nombre']),
    programados: _entero(f['programados']),
    faltan: _entero(f['faltan']),
    mensaje: '${f['mensaje'] ?? ''}',
  );

  /// El mensaje del servidor; si viniera vacío, uno equivalente.
  String get linea => mensaje.trim().isNotEmpty
      ? mensaje.trim()
      : 'En el puesto $puestoNombre faltan $faltan guardias';
}

class FaltaPeriodo {
  final String guardiaId;
  final String codigoCarnet;
  final String nombre;
  final String puestoNombre;
  final int diasProgramados;
  final int ausencias;
  final int salidasAnticipadas;
  final int tardanzasNoCompensadas;
  final double diasDescuento;

  const FaltaPeriodo({
    required this.guardiaId,
    required this.codigoCarnet,
    required this.nombre,
    required this.puestoNombre,
    required this.diasProgramados,
    required this.ausencias,
    required this.salidasAnticipadas,
    required this.tardanzasNoCompensadas,
    required this.diasDescuento,
  });

  factory FaltaPeriodo.desdeFila(Map<String, dynamic> f) => FaltaPeriodo(
    guardiaId: '${f['guardia_id']}',
    codigoCarnet: '${f['codigo_carnet'] ?? ''}',
    nombre: '${f['nombre_completo'] ?? '(nombre no disponible)'}',
    puestoNombre: '${f['puesto_nombre'] ?? 'Sin puesto'}',
    diasProgramados: _entero(f['dias_programados']),
    ausencias: _entero(f['ausencias']),
    salidasAnticipadas: _entero(f['salidas_anticipadas']),
    tardanzasNoCompensadas: _entero(f['tardanzas_no_compensadas']),
    diasDescuento: f['dias_descuento'] is num
        ? (f['dias_descuento'] as num).toDouble()
        : double.tryParse('${f['dias_descuento']}') ?? 0,
  );

  /// "3" o "2.5".
  String get textoDescuento => numeroCorto(diasDescuento);
}

/// 3.0 → "3"; 2.5 → "2.5".
String numeroCorto(double n) =>
    n % 1 == 0 ? n.toStringAsFixed(0) : n.toStringAsFixed(1);

// ---------- Faltantes: total y texto de WhatsApp ----------

/// Solo los puestos donde falta alguien, de más a menos faltantes.
List<Faltante> conFaltantes(List<Faltante> lista) =>
    lista.where((f) => f.faltan > 0).toList()..sort((a, b) {
      final c = b.faltan.compareTo(a.faltan);
      return c != 0 ? c : a.puestoNombre.compareTo(b.puestoNombre);
    });

int totalFaltantes(List<Faltante> lista) =>
    lista.fold(0, (s, f) => s + (f.faltan > 0 ? f.faltan : 0));

/// Texto para compartir por WhatsApp:
/// "Faltantes SGS - dd/MM/yyyy", una línea por puesto y el total.
String textoWhatsappFaltantes(String fecha, List<Faltante> lista) {
  final puestos = conFaltantes(lista);
  final total = totalFaltantes(lista);
  final b = StringBuffer('Faltantes SGS - ${fechaCorta(fecha)}\n');
  if (puestos.isEmpty) {
    b.write('\nNo faltan guardias.');
    return b.toString();
  }
  b.writeln();
  for (final f in puestos) {
    b.writeln(f.linea);
  }
  b.write(
    '\nTotal: $total ${total == 1 ? 'guardia falta' : 'guardias faltan'}',
  );
  return b.toString();
}

// ---------- Períodos ----------

/// Último día del mes (28, 29, 30 o 31).
int ultimoDiaDelMes(int anio, int mes) => DateTime.utc(anio, mes + 1, 0).day;

/// Día 1 al 15 del mes.
({String desde, String hasta}) primeraQuincena(int anio, int mes) => (
  desde: textoDeFecha(DateTime.utc(anio, mes, 1)),
  hasta: textoDeFecha(DateTime.utc(anio, mes, 15)),
);

/// Día 16 al último día del mes.
({String desde, String hasta}) segundaQuincena(int anio, int mes) => (
  desde: textoDeFecha(DateTime.utc(anio, mes, 16)),
  hasta: textoDeFecha(DateTime.utc(anio, mes, ultimoDiaDelMes(anio, mes))),
);

/// Días del rango contando ambos extremos.
int diasEntre(String desde, String hasta) =>
    DateTime.parse(hasta).difference(DateTime.parse(desde)).inDays + 1;

/// Rango válido: desde <= hasta y máximo 31 días.
String? validarRango31(String desde, String hasta) {
  if (desde.compareTo(hasta) > 0) {
    return 'La fecha inicial no puede ser mayor que la final.';
  }
  if (diasEntre(desde, hasta) > maxDiasFaltasPeriodo) {
    return 'El rango puede ser de máximo $maxDiasFaltasPeriodo días.';
  }
  return null;
}

/// "dd/MM/yyyy al dd/MM/yyyy".
String textoPeriodo(String desde, String hasta) =>
    '${fechaCorta(desde)} al ${fechaCorta(hasta)}';

/// Texto para compartir la lista de faltas del período.
String textoCompartirFaltas(
  String desde,
  String hasta,
  List<FaltaPeriodo> lista,
) {
  final b = StringBuffer(
    'Faltas del período SGS - ${textoPeriodo(desde, hasta)}\n',
  );
  if (lista.isEmpty) {
    b.write('\nNingún guardia tiene días de descuento.');
    return b.toString();
  }
  b.writeln();
  for (final f in lista) {
    final carnet = f.codigoCarnet.isEmpty ? '' : ' (${f.codigoCarnet})';
    b.writeln(
      '${f.nombre}$carnet - ${f.puestoNombre}: ${f.textoDescuento} día(s) '
      'de descuento. Ausencias ${f.ausencias}, salidas anticipadas '
      '${f.salidasAnticipadas}, tardanzas no compensadas '
      '${f.tardanzasNoCompensadas}, días programados ${f.diasProgramados}.',
    );
  }
  b.write('\nTotal: ${lista.length} guardia(s)');
  return b.toString();
}

// ---------- Servicio ----------

class FaltasService {
  const FaltasService();

  Future<List<Faltante>> faltantes(String fecha) async {
    final filas = await supabase.rpc(
      'faltantes_por_puesto',
      params: {'p_fecha': fecha},
    );
    return [
      for (final f in filas as List)
        Faltante.desdeFila(Map<String, dynamic>.from(f as Map)),
    ];
  }

  /// Ya viene de mayor a menor días de descuento.
  Future<List<FaltaPeriodo>> faltasPeriodo(String desde, String hasta) async {
    final filas = await supabase.rpc(
      'faltas_periodo',
      params: {'p_desde': desde, 'p_hasta': hasta},
    );
    return [
      for (final f in filas as List)
        FaltaPeriodo.desdeFila(Map<String, dynamic>.from(f as Map)),
    ];
  }
}

int _entero(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

String? _textoONulo(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}
