// lib/features/administracion/inicio_admin_datos.dart
// Lógica pura del "Inicio" de Administración (Paso 17b). Todo se arma en el
// cliente con lo que devuelven las funciones existentes (planilla_detalle,
// bajas_listar, faltas_periodo, faltantes_por_puesto, faltistas_del_dia,
// ausencias_listar, reportes_ausencia_listar, expedientes_listar y
// documentos_alertas); no hay funciones nuevas de base de datos.
// - Períodos: Hoy, Esta semana, Este mes, Quincena actual y Rango.
// - Directorio de guardias para el buscador global.
// - Resumen por región y filas de "Ausencias y faltas".
import '../../core/fecha_honduras.dart';
import '../../core/tabla.dart' show normalizarBusqueda;
import '../ausencias/ausencias_service.dart';
import '../bajas/bajas_service.dart';
import '../expedientes/expedientes_modelos.dart';
import '../faltas/faltas_service.dart';
import 'planilla_detalle_service.dart';

// ---------- Período ----------

enum PeriodoInicio { hoy, semana, mes, quincena, rango }

String nombrePeriodo(PeriodoInicio p) => switch (p) {
  PeriodoInicio.hoy => 'Hoy',
  PeriodoInicio.semana => 'Esta semana',
  PeriodoInicio.mes => 'Este mes',
  PeriodoInicio.quincena => 'Quincena actual',
  PeriodoInicio.rango => 'Rango',
};

/// Fechas del período. La semana empieza el lunes; semana y mes llegan
/// hasta hoy; la quincena es completa (1–15 o 16–fin), como la planilla.
({String desde, String hasta}) rangoDePeriodo(
  PeriodoInicio p,
  String hoy, {
  String? desde,
  String? hasta,
}) {
  final d = DateTime.parse(hoy);
  return switch (p) {
    PeriodoInicio.hoy => (desde: hoy, hasta: hoy),
    PeriodoInicio.semana => (
      desde: sumarDias(hoy, -(d.weekday - 1)),
      hasta: hoy,
    ),
    PeriodoInicio.mes => (desde: '${hoy.substring(0, 8)}01', hasta: hoy),
    PeriodoInicio.quincena =>
      d.day <= 15
          ? primeraQuincena(d.year, d.month)
          : segundaQuincena(d.year, d.month),
    PeriodoInicio.rango => (
      desde: desde ?? '${hoy.substring(0, 8)}01',
      hasta: hasta ?? hoy,
    ),
  };
}

/// ¿El rango [desde, hasta] toca el período?
bool seCruza(String desde, String hasta, String pDesde, String pHasta) =>
    desde.compareTo(pHasta) <= 0 && hasta.compareTo(pDesde) >= 0;

// ---------- Directorio de guardias ----------

class GuardiaInicio {
  final String guardiaId;
  final String nombre;
  final String codigoCarnet;
  final String? regionId;
  final String regionNombre;
  final String puestoNombre;
  final bool deBaja;
  final String? fechaBaja;
  final String? motivoBaja;

  const GuardiaInicio({
    required this.guardiaId,
    required this.nombre,
    this.codigoCarnet = '',
    this.regionId,
    this.regionNombre = 'Sin región',
    this.puestoNombre = 'Sin puesto',
    this.deBaja = false,
    this.fechaBaja,
    this.motivoBaja,
  });

  factory GuardiaInicio.dePlanilla(FilaPlanilla f) => GuardiaInicio(
    guardiaId: f.guardiaId,
    nombre: f.nombre,
    codigoCarnet: f.codigoCarnet,
    regionId: f.regionId,
    regionNombre: f.regionNombre,
    puestoNombre: f.puestoNombre,
    deBaja: f.deBaja,
    fechaBaja: f.fechaBaja,
    motivoBaja: f.deBaja ? f.motivoCorto : null,
  );

  factory GuardiaInicio.deBaja(Baja b) => GuardiaInicio(
    guardiaId: b.guardiaId,
    nombre: b.nombre,
    codigoCarnet: b.codigoCarnet,
    regionId: b.regionId,
    regionNombre: b.regionNombre,
    puestoNombre: b.puestoNombre,
    deBaja: !b.reactivada,
    fechaBaja: b.reactivada ? null : b.fecha,
    motivoBaja: b.reactivada ? null : b.motivoCorto,
  );

  factory GuardiaInicio.deExpediente(ResumenExpediente r) => GuardiaInicio(
    guardiaId: r.guardiaId,
    nombre: r.nombre,
    codigoCarnet: r.codigoCarnet,
    regionNombre: r.regionNombre,
    puestoNombre: r.puestoNombre,
  );

  /// "Activo" o "Baja el 01/12/2026 · motivo".
  String get estadoTexto => !deBaja
      ? 'Activo'
      : [
          fechaBaja == null ? 'Baja' : 'Baja el ${fechaCorta(fechaBaja!)}',
          if (motivoBaja != null && motivoBaja!.isNotEmpty) motivoBaja!,
        ].join(' · ');
}

/// Une a todos los guardias conocidos. La planilla manda (región, puesto y
/// estado del período); luego las bajas y por último los expedientes.
Map<String, GuardiaInicio> armarDirectorio({
  List<FilaPlanilla> planilla = const [],
  List<Baja> bajas = const [],
  List<ResumenExpediente> expedientes = const [],
}) {
  final m = <String, GuardiaInicio>{};
  for (final r in expedientes) {
    m[r.guardiaId] = GuardiaInicio.deExpediente(r);
  }
  // Las bajas vienen por fecha; la última del guardia es la que vale.
  final ordenadas = [...bajas]..sort((a, b) => a.fecha.compareTo(b.fecha));
  for (final b in ordenadas) {
    m[b.guardiaId] = GuardiaInicio.deBaja(b);
  }
  for (final f in planilla) {
    m[f.guardiaId] = GuardiaInicio.dePlanilla(f);
  }
  return m;
}

/// Buscador global: nombre o carnet (sin tildes ni mayúsculas). Primero los
/// que empiezan con el texto, luego por nombre.
List<GuardiaInicio> buscarGuardias(
  Iterable<GuardiaInicio> guardias,
  String texto, {
  int limite = 8,
}) {
  final q = normalizarBusqueda(texto);
  if (q.isEmpty) return const [];
  final r = [
    for (final g in guardias)
      if (normalizarBusqueda(g.nombre).contains(q) ||
          normalizarBusqueda(g.codigoCarnet).contains(q))
        g,
  ];
  int peso(GuardiaInicio g) =>
      normalizarBusqueda(g.nombre).startsWith(q) ||
          normalizarBusqueda(g.codigoCarnet).startsWith(q)
      ? 0
      : 1;
  r.sort((a, b) {
    final c = peso(a).compareTo(peso(b));
    return c != 0 ? c : a.nombre.compareTo(b.nombre);
  });
  return r.take(limite).toList();
}

// ---------- Resumen por región ----------

class ResumenRegionInicio {
  final String? regionId;
  final String regionNombre;
  final int activos;
  final int bajas;
  final int faltas;
  final int diasDescuento;
  final double neto;

  const ResumenRegionInicio({
    this.regionId,
    required this.regionNombre,
    this.activos = 0,
    this.bajas = 0,
    this.faltas = 0,
    this.diasDescuento = 0,
    this.neto = 0,
  });
}

/// Una fila por región: guardias activos, bajas, faltas (días de ausencia
/// del período), días de descuento y neto. Las faltas se ubican por la
/// región del guardia en la planilla.
List<ResumenRegionInicio> resumenPorRegion({
  required List<FilaPlanilla> planilla,
  List<Baja> bajas = const [],
  List<FaltaPeriodo> faltas = const [],
}) {
  final acc =
      <
        String,
        ({
          String? id,
          String nombre,
          int activos,
          int bajas,
          int faltas,
          int dias,
          double neto,
        })
      >{};
  String clave(String? id, String nombre) => id ?? 'n:$nombre';
  void sumar(
    String? id,
    String nombre, {
    int activos = 0,
    int bajasN = 0,
    int faltasN = 0,
    int dias = 0,
    double neto = 0,
  }) {
    final k = clave(id, nombre);
    final p =
        acc[k] ??
        (
          id: id,
          nombre: nombre,
          activos: 0,
          bajas: 0,
          faltas: 0,
          dias: 0,
          neto: 0.0,
        );
    acc[k] = (
      id: p.id ?? id,
      nombre: p.nombre,
      activos: p.activos + activos,
      bajas: p.bajas + bajasN,
      faltas: p.faltas + faltasN,
      dias: p.dias + dias,
      neto: p.neto + neto,
    );
  }

  final regionDe = <String, FilaPlanilla>{};
  for (final f in planilla) {
    regionDe[f.guardiaId] = f;
    sumar(
      f.regionId,
      f.regionNombre,
      activos: f.deBaja ? 0 : 1,
      dias: f.diasDescuento,
      neto: f.neto,
    );
  }
  for (final b in bajas) {
    sumar(b.regionId, b.regionNombre, bajasN: 1);
  }
  for (final f in faltas) {
    final p = regionDe[f.guardiaId];
    sumar(p?.regionId, p?.regionNombre ?? 'Sin región', faltasN: f.ausencias);
  }
  final l = [
    for (final v in acc.values)
      ResumenRegionInicio(
        regionId: v.id,
        regionNombre: v.nombre,
        activos: v.activos,
        bajas: v.bajas,
        faltas: v.faltas,
        diasDescuento: v.dias,
        neto: v.neto,
      ),
  ];
  l.sort((a, b) {
    final sa = a.regionNombre == 'Sin región',
        sb = b.regionNombre == 'Sin región';
    if (sa != sb) return sa ? 1 : -1;
    return a.regionNombre.toLowerCase().compareTo(b.regionNombre.toLowerCase());
  });
  return l;
}

// ---------- Ausencias y faltas ----------

class FilaAusenciaFalta {
  final String guardiaId;
  final String nombre;
  final String codigoCarnet;
  final String puestoNombre;
  final String regionNombre;

  /// "Falta" o el tipo de ausencia justificada ("Incapacidad", ...).
  final String tipo;
  final bool justificada;
  final String fechas;
  final String desde; // para ordenar
  final double dias;

  /// Motivo (ausencia) o detalle de faltas, salidas y tardanzas.
  final String motivo;

  const FilaAusenciaFalta({
    required this.guardiaId,
    required this.nombre,
    this.codigoCarnet = '',
    this.puestoNombre = 'Sin puesto',
    this.regionNombre = 'Sin región',
    required this.tipo,
    required this.justificada,
    required this.fechas,
    required this.desde,
    required this.dias,
    this.motivo = '',
  });
}

String _veces(int n, String singular, String plural) =>
    '$n ${n == 1 ? singular : plural}';

/// Detalle de una fila de faltas_periodo.
String detalleFaltas(FaltaPeriodo f) => [
  if (f.ausencias > 0) _veces(f.ausencias, 'falta', 'faltas'),
  if (f.salidasAnticipadas > 0)
    _veces(f.salidasAnticipadas, 'salida anticipada', 'salidas anticipadas'),
  if (f.tardanzasNoCompensadas > 0)
    _veces(
      f.tardanzasNoCompensadas,
      'tardanza no compensada',
      'tardanzas no compensadas',
    ),
].join(' · ');

/// Faltas del período (con descuento) y ausencias justificadas que tocan el
/// período (sin las anuladas), con región y puesto del directorio.
List<FilaAusenciaFalta> filasAusenciasFaltas({
  required String desde,
  required String hasta,
  List<FaltaPeriodo> faltas = const [],
  List<Ausencia> ausencias = const [],
  Map<String, GuardiaInicio> directorio = const {},
}) => [
  for (final f in faltas)
    FilaAusenciaFalta(
      guardiaId: f.guardiaId,
      nombre: f.nombre,
      codigoCarnet: f.codigoCarnet,
      puestoNombre: f.puestoNombre,
      regionNombre: directorio[f.guardiaId]?.regionNombre ?? 'Sin región',
      tipo: 'Falta',
      justificada: false,
      fechas: textoPeriodo(desde, hasta),
      desde: desde,
      dias: f.diasDescuento,
      motivo: detalleFaltas(f),
    ),
  for (final a in ausencias)
    if (!a.anulada && seCruza(a.desde, a.hasta, desde, hasta))
      FilaAusenciaFalta(
        guardiaId: a.guardiaId,
        nombre: a.nombre,
        codigoCarnet: a.codigoCarnet,
        puestoNombre: directorio[a.guardiaId]?.puestoNombre ?? 'Sin puesto',
        regionNombre: directorio[a.guardiaId]?.regionNombre ?? 'Sin región',
        tipo: nombreTipoAusencia(a.tipo),
        justificada: true,
        fechas: a.rango,
        desde: a.desde,
        dias: a.dias.toDouble(),
        motivo: a.motivo,
      ),
];

/// Guardias activos sin salario fijado en la planilla del período.
List<FilaPlanilla> sinSalario(List<FilaPlanilla> planilla) => [
  for (final f in planilla)
    if (!f.deBaja && (f.sinSalario || f.salarioDiario == null)) f,
];
