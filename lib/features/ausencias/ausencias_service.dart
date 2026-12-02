// lib/features/ausencias/ausencias_service.dart
// Ausencias justificadas: incapacidades, permisos, vacaciones (migración
// 010) y duelo (migración 011).
// - registrar_ausencia / anular_ausencia: solo rrhh.
// - ausencias_listar: rrhh, gerencia, jefe_operaciones y monitoreo. Por
//   defecto el servidor trae desde 30 días atrás hasta 60 días adelante.
// - ausencias_del_puesto: para el supervisor al pasar lista.
// El servidor valida planilla cerrada, traslapes y rangos; sus mensajes se
// muestran tal cual. Las fechas salen de fecha_honduras.dart.
import '../../core/fecha_honduras.dart';
import '../../core/supabase.dart';

const tiposAusencia = [
  'incapacidad',
  'permiso_con_goce',
  'permiso_sin_goce',
  'vacaciones',
  'duelo',
];

const minCaracteresMotivo = 5;
const maxCaracteresMotivo = 500;
const maxDiasAusencia = 180;

/// Duelo (fallecimiento de familiar, con goce): máximo 10 días.
const maxDiasDuelo = 10;

String nombreTipoAusencia(String tipo) => switch (tipo) {
  'incapacidad' => 'Incapacidad',
  'permiso_con_goce' => 'Permiso con goce',
  'permiso_sin_goce' => 'Permiso sin goce',
  'vacaciones' => 'Vacaciones',
  'duelo' => 'Duelo',
  _ => tipo,
};

/// Tono del chip; la pantalla lo traduce a colores.
enum TonoAusencia { azul, verde, naranja, morado, grisOscuro }

/// Chip: azul Incapacidad, verde Permiso con goce, naranja Permiso sin
/// goce, morado Vacaciones, gris oscuro Duelo.
({String texto, TonoAusencia tono}) chipTipoAusencia(
  String tipo,
) => switch (tipo) {
  'incapacidad' => (texto: 'Incapacidad', tono: TonoAusencia.azul),
  'permiso_con_goce' => (texto: 'Permiso con goce', tono: TonoAusencia.verde),
  'permiso_sin_goce' => (texto: 'Permiso sin goce', tono: TonoAusencia.naranja),
  'vacaciones' => (texto: 'Vacaciones', tono: TonoAusencia.morado),
  'duelo' => (texto: 'Duelo', tono: TonoAusencia.grisOscuro),
  _ => (texto: tipo, tono: TonoAusencia.azul),
};

/// Efecto del tipo en la planilla (se muestra debajo del tipo).
String efectoEnPlanilla(String tipo) => switch (tipo) {
  'permiso_sin_goce' =>
    'Cada día programado se cuenta como día de descuento, salvo que el '
        'guardia haya trabajado ese día.',
  _ => 'No se descuenta. El guardia no aparece como faltista.',
};

/// Días del rango, contando desde y hasta.
int diasDeAusencia(String desde, String hasta) =>
    DateTime.parse(hasta).difference(DateTime.parse(desde)).inDays + 1;

/// "1 día" / "N días".
String textoDias(int n) => n == 1 ? '1 día' : '$n días';

/// Fechas válidas: hasta no antes de desde y máximo 180 días (10 si es
/// duelo).
String? validarFechasAusencia(String desde, String hasta, {String? tipo}) {
  if (hasta.compareTo(desde) < 0) {
    return 'La fecha "hasta" no puede ser antes de "desde".';
  }
  if (tipo == 'duelo' && diasDeAusencia(desde, hasta) > maxDiasDuelo) {
    return 'El duelo puede durar máximo  días.';
  }
  if (diasDeAusencia(desde, hasta) > maxDiasAusencia) {
    return 'Una ausencia puede durar máximo $maxDiasAusencia días.';
  }
  return null;
}

/// Motivo de 5 a 500 caracteres (sin espacios al inicio y al final).
String? validarMotivoAusencia(String texto) {
  final n = texto.trim().length;
  if (n < minCaracteresMotivo) {
    return 'Escribe al menos $minCaracteresMotivo caracteres.';
  }
  if (n > maxCaracteresMotivo) {
    return 'Máximo $maxCaracteresMotivo caracteres.';
  }
  return null;
}

/// "N / 500".
String contadorMotivo(String texto) =>
    '${texto.trim().length} / $maxCaracteresMotivo';

/// Resumen antes de guardar: "5 días, del 02/12/2026 al 06/12/2026".
String resumenAusencia(String desde, String hasta) =>
    '${textoDias(diasDeAusencia(desde, hasta))}, '
    'del ${fechaCorta(desde)} al ${fechaCorta(hasta)}';

/// "yyyy-MM-dd" → "dd/MM".
String diaMes(String fecha) {
  final p = fecha.split('-');
  return p.length == 3 ? '${p[2]}/${p[1]}' : fecha;
}

/// Texto bajo el chip en el pase de lista.
const textoNoHaceFaltaMarcar = 'Justificado: no hace falta marcarlo';

/// Chip del supervisor: "Incapacidad hasta 05/12" (o el tipo que sea).
String textoJustificado(String tipo, String? hasta) {
  final nombre = nombreTipoAusencia(tipo);
  return hasta == null || hasta.isEmpty
      ? nombre
      : '$nombre hasta ${diaMes(hasta)}';
}

// ---------- Modelos ----------

class Ausencia {
  final String id;
  final String guardiaId;
  final String codigoCarnet;
  final String nombre;
  final String tipo;
  final String desde; // yyyy-MM-dd
  final String hasta;
  final String motivo;
  final DateTime? creadoEn;
  final bool anulada;
  final String? motivoAnulacion;

  const Ausencia({
    required this.id,
    required this.guardiaId,
    required this.codigoCarnet,
    required this.nombre,
    required this.tipo,
    required this.desde,
    required this.hasta,
    required this.motivo,
    required this.creadoEn,
    required this.anulada,
    required this.motivoAnulacion,
  });

  factory Ausencia.desdeFila(Map<String, dynamic> f) => Ausencia(
    id: '${f['id']}',
    guardiaId: '${f['guardia_id']}',
    codigoCarnet: '${f['codigo_carnet'] ?? ''}',
    nombre: '${f['nombre_completo'] ?? '(nombre no disponible)'}',
    tipo: '${f['tipo'] ?? ''}',
    desde: _fecha(f['desde']),
    hasta: _fecha(f['hasta']),
    motivo: '${f['motivo'] ?? ''}',
    creadoEn: DateTime.tryParse('${f['creado_en']}')?.toUtc(),
    anulada: f['anulada'] == true,
    motivoAnulacion: _textoONulo(f['motivo_anulacion']),
  );

  int get dias => diasDeAusencia(desde, hasta);

  String get rango => desde == hasta
      ? fechaCorta(desde)
      : '${fechaCorta(desde)} al ${fechaCorta(hasta)}';
}

/// Una fila de ausencias_del_puesto.
class AusenciaPuesto {
  final String guardiaId;
  final String tipo;
  final String? hasta;

  const AusenciaPuesto({
    required this.guardiaId,
    required this.tipo,
    required this.hasta,
  });

  factory AusenciaPuesto.desdeFila(Map<String, dynamic> f) => AusenciaPuesto(
    guardiaId: '${f['guardia_id']}',
    tipo: '${f['tipo'] ?? ''}',
    hasta: f['hasta'] == null ? null : _fecha(f['hasta']),
  );

  String get texto => textoJustificado(tipo, hasta);
}

/// Activas primero (la que empieza antes arriba); luego las anuladas.
List<Ausencia> ordenarAusencias(List<Ausencia> lista) =>
    [...lista]..sort((a, b) {
      if (a.anulada != b.anulada) return a.anulada ? 1 : -1;
      final c = a.desde.compareTo(b.desde);
      return c != 0 ? c : a.nombre.compareTo(b.nombre);
    });

// ---------- Servicio ----------

class AusenciasService {
  const AusenciasService();

  Future<List<Ausencia>> listar({bool incluirAnuladas = false}) async {
    final filas = await supabase.rpc(
      'ausencias_listar',
      params: {'p_incluir_anuladas': incluirAnuladas},
    );
    return ordenarAusencias([
      for (final f in filas as List)
        Ausencia.desdeFila(Map<String, dynamic>.from(f as Map)),
    ]);
  }

  Future<String> registrar({
    required String guardiaId,
    required String tipo,
    required String desde,
    required String hasta,
    required String motivo,
  }) async {
    final id = await supabase.rpc(
      'registrar_ausencia',
      params: {
        'p_guardia_id': guardiaId,
        'p_tipo': tipo,
        'p_desde': desde,
        'p_hasta': hasta,
        'p_motivo': motivo.trim(),
      },
    );
    return '$id';
  }

  Future<void> anular(String ausenciaId, String motivo) async {
    await supabase.rpc(
      'anular_ausencia',
      params: {'p_ausencia_id': ausenciaId, 'p_motivo': motivo.trim()},
    );
  }

  /// Ausencias de hoy en el puesto, por guardia.
  Future<Map<String, AusenciaPuesto>> delPuesto(String puestoId) async {
    final filas = await supabase.rpc(
      'ausencias_del_puesto',
      params: {'p_puesto_id': puestoId, 'p_fecha': hoyHonduras()},
    );
    return {
      for (final f in filas as List)
        '${(f as Map)['guardia_id']}': AusenciaPuesto.desdeFila(
          Map<String, dynamic>.from(f),
        ),
    };
  }
}

String _fecha(Object? v) {
  final s = '${v ?? ''}';
  return s.length >= 10 ? s.substring(0, 10) : s;
}

String? _textoONulo(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}
