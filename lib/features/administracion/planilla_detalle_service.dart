// lib/features/administracion/planilla_detalle_service.dart
// Planilla por región y puesto (planilla_detalle, migración 011): una fila
// por guardia; máximo 31 días. Roles: administracion, rrhh y gerencia.
// Aquí se agrupa por región y puesto con subtotales y total general, y se
// arman las filas del Excel y del PDF (la misma tabla en los tres lugares).
// cerrar_planilla también la puede usar administracion; sus errores se
// muestran tal cual.
import '../../core/fecha_honduras.dart';
import '../../core/supabase.dart';
import '../bajas/bajas_service.dart' show motivoCortoBaja, textoPagarHasta;

class FilaPlanilla {
  final String? regionId;
  final String regionNombre;
  final String? puestoId;
  final String puestoNombre;
  final String guardiaId;
  final String codigoCarnet;
  final String nombre;
  final String estado; // activo | baja
  final String? fechaBaja;
  final String? tipoBaja;
  final String? motivoBaja;
  final int diasProgramados;
  final int diasJustificados;
  final int diasDescuento;
  final int diasAPagar;
  final double? salarioDiario;
  final double bruto;
  final double descuento;
  final double neto;
  final bool sinSalario;

  const FilaPlanilla({
    this.regionId,
    required this.regionNombre,
    this.puestoId,
    required this.puestoNombre,
    required this.guardiaId,
    required this.codigoCarnet,
    required this.nombre,
    this.estado = 'activo',
    this.fechaBaja,
    this.tipoBaja,
    this.motivoBaja,
    this.diasProgramados = 0,
    this.diasJustificados = 0,
    this.diasDescuento = 0,
    this.diasAPagar = 0,
    this.salarioDiario,
    this.bruto = 0,
    this.descuento = 0,
    this.neto = 0,
    this.sinSalario = false,
  });

  factory FilaPlanilla.desdeFila(Map<String, dynamic> f) => FilaPlanilla(
    regionId: _textoONulo(f['region_id']),
    regionNombre: _textoONulo(f['region_nombre']) ?? 'Sin región',
    puestoId: _textoONulo(f['puesto_id']),
    puestoNombre: _textoONulo(f['puesto_nombre']) ?? 'Sin puesto',
    guardiaId: '${f['guardia_id']}',
    codigoCarnet: '${f['codigo_carnet'] ?? ''}',
    nombre: '${f['nombre_completo'] ?? '(nombre no disponible)'}',
    estado: '${f['estado'] ?? 'activo'}',
    fechaBaja: _fecha(f['fecha_baja']),
    tipoBaja: _textoONulo(f['tipo_baja']),
    motivoBaja: _textoONulo(f['motivo_baja']),
    diasProgramados: _entero(f['dias_programados']),
    diasJustificados: _entero(f['dias_justificados']),
    diasDescuento: _entero(f['dias_descuento']),
    diasAPagar: _entero(f['dias_a_pagar']),
    salarioDiario: _decimalONulo(f['salario_diario']),
    bruto: _decimalONulo(f['bruto']) ?? 0,
    descuento: _decimalONulo(f['descuento']) ?? 0,
    neto: _decimalONulo(f['neto']) ?? 0,
    sinSalario: f['sin_salario'] == true,
  );

  bool get deBaja => estado == 'baja';

  /// "pagar hasta DD/MM" (vacío si no hay fecha de baja).
  String get pagarHasta => fechaBaja == null ? '' : textoPagarHasta(fechaBaja!);

  String get motivoCorto => motivoCortoBaja(tipoBaja, motivoBaja);

  /// Columna "Observaciones" (Paso 17b): sin salario, días justificados,
  /// días de descuento y fecha de baja.
  String get observaciones => [
    if (sinSalario || salarioDiario == null) 'Sin salario fijado',
    if (diasJustificados > 0)
      diasJustificados == 1
          ? '1 día justificado'
          : '$diasJustificados días justificados',
    if (diasDescuento > 0)
      diasDescuento == 1
          ? '1 día de descuento'
          : '$diasDescuento días de descuento',
    if (deBaja && fechaBaja != null) 'Baja el ${fechaCorta(fechaBaja!)}',
  ].join(' · ');

  /// Texto del estado para Excel y PDF.
  String get estadoTexto => !deBaja
      ? 'Activo'
      : [
          'Baja',
          if (pagarHasta.isNotEmpty) pagarHasta,
          motivoCorto,
        ].join(' · ');
}

class TotalesPlanillaDetalle {
  final int guardias;
  final int bajas;
  final int sinSalario;
  final int diasProgramados;
  final int diasJustificados;
  final int diasDescuento;
  final int diasAPagar;
  final double bruto;
  final double descuento;
  final double neto;

  const TotalesPlanillaDetalle({
    this.guardias = 0,
    this.bajas = 0,
    this.sinSalario = 0,
    this.diasProgramados = 0,
    this.diasJustificados = 0,
    this.diasDescuento = 0,
    this.diasAPagar = 0,
    this.bruto = 0,
    this.descuento = 0,
    this.neto = 0,
  });

  factory TotalesPlanillaDetalle.de(Iterable<FilaPlanilla> filas) {
    var t = const TotalesPlanillaDetalle();
    for (final f in filas) {
      t = TotalesPlanillaDetalle(
        guardias: t.guardias + 1,
        bajas: t.bajas + (f.deBaja ? 1 : 0),
        sinSalario: t.sinSalario + (f.sinSalario ? 1 : 0),
        diasProgramados: t.diasProgramados + f.diasProgramados,
        diasJustificados: t.diasJustificados + f.diasJustificados,
        diasDescuento: t.diasDescuento + f.diasDescuento,
        diasAPagar: t.diasAPagar + f.diasAPagar,
        bruto: t.bruto + f.bruto,
        descuento: t.descuento + f.descuento,
        neto: t.neto + f.neto,
      );
    }
    return t;
  }
}

class GrupoPuesto {
  final String? puestoId;
  final String nombre;
  final List<FilaPlanilla> filas;
  final TotalesPlanillaDetalle totales;

  GrupoPuesto(this.puestoId, this.nombre, this.filas)
    : totales = TotalesPlanillaDetalle.de(filas);

  /// Clave para expandir o contraer.
  String get clave => 'p:${puestoId ?? nombre}';
}

class GrupoRegion {
  final String? regionId;
  final String nombre;
  final List<GrupoPuesto> puestos;
  final TotalesPlanillaDetalle totales;

  GrupoRegion(this.regionId, this.nombre, this.puestos)
    : totales = TotalesPlanillaDetalle.de([
        for (final p in puestos) ...p.filas,
      ]);

  String get clave => 'r:${regionId ?? nombre}';
}

class PlanillaAgrupada {
  final List<GrupoRegion> regiones;
  final TotalesPlanillaDetalle total;

  PlanillaAgrupada(this.regiones)
    : total = TotalesPlanillaDetalle.de([
        for (final r in regiones)
          for (final p in r.puestos) ...p.filas,
      ]);

  bool get vacia => regiones.isEmpty;
}

int _porNombre(String a, String b) =>
    a.toLowerCase().compareTo(b.toLowerCase());

/// Agrupa por región y luego por puesto (todo por nombre).
PlanillaAgrupada agruparPlanilla(List<FilaPlanilla> filas) {
  final regiones =
      <
        String,
        ({
          String? id,
          String nombre,
          Map<String, List<FilaPlanilla>> puestos,
          Map<String, String?> ids,
        })
      >{};
  for (final f in filas) {
    final rk = f.regionId ?? f.regionNombre;
    final r = regiones.putIfAbsent(
      rk,
      () => (id: f.regionId, nombre: f.regionNombre, puestos: {}, ids: {}),
    );
    final pk = f.puestoId ?? f.puestoNombre;
    r.puestos.putIfAbsent(pk, () => []).add(f);
    r.ids[pk] = f.puestoId;
  }
  final lista = [
    for (final r in regiones.values)
      GrupoRegion(
        r.id,
        r.nombre,
        [
          for (final e in r.puestos.entries)
            GrupoPuesto(
              r.ids[e.key],
              e.value.first.puestoNombre,
              [...e.value]..sort((a, b) => _porNombre(a.nombre, b.nombre)),
            ),
        ]..sort((a, b) => _porNombre(a.nombre, b.nombre)),
      ),
  ]..sort((a, b) => _porNombre(a.nombre, b.nombre));
  return PlanillaAgrupada(lista);
}

// ---------- Filas del Excel y del PDF ----------

const columnasPlanilla = [
  'Carnet',
  'Nombre',
  'Estado',
  'Días programados',
  'Días justificados',
  'Días de descuento',
  'Días a pagar',
  'Salario diario',
  'Bruto',
  'Descuento',
  'Neto',
  'Observaciones',
];

const columnasResumen = [
  'Región',
  'Guardias',
  'Bajas',
  'Días programados',
  'Días justificados',
  'Días de descuento',
  'Días a pagar',
  'Bruto',
  'Descuento',
  'Neto',
];

enum TipoFilaExcel { encabezado, puesto, guardia, guardiaBaja, subtotal, total }

/// Una fila: celdas String, int, double o null (vacía).
class FilaExcel {
  final TipoFilaExcel tipo;
  final List<Object?> celdas;

  const FilaExcel(this.tipo, this.celdas);
}

String textoGuardias(int n) => n == 1 ? '1 guardia' : '$n guardias';

List<Object?> _totalesComoCeldas(
  String carnet,
  String nombre,
  TotalesPlanillaDetalle t,
) => [
  carnet,
  nombre,
  textoGuardias(t.guardias),
  t.diasProgramados,
  t.diasJustificados,
  t.diasDescuento,
  t.diasAPagar,
  null,
  t.bruto,
  t.descuento,
  t.neto,
  '',
];

/// Hoja de una región: encabezados; por puesto, su título, sus guardias y
/// su subtotal; al final el total de la región.
List<FilaExcel> filasHojaRegion(GrupoRegion r) => [
  const FilaExcel(TipoFilaExcel.encabezado, columnasPlanilla),
  for (final p in r.puestos) ...[
    FilaExcel(TipoFilaExcel.puesto, ['', 'Puesto: ${p.nombre}']),
    for (final f in p.filas)
      FilaExcel(f.deBaja ? TipoFilaExcel.guardiaBaja : TipoFilaExcel.guardia, [
        f.codigoCarnet,
        f.nombre,
        f.estadoTexto,
        f.diasProgramados,
        f.diasJustificados,
        f.diasDescuento,
        f.diasAPagar,
        f.sinSalario || f.salarioDiario == null
            ? 'Sin salario'
            : f.salarioDiario,
        f.bruto,
        f.descuento,
        f.neto,
        f.observaciones,
      ]),
    FilaExcel(
      TipoFilaExcel.subtotal,
      _totalesComoCeldas('', 'Subtotal ${p.nombre}', p.totales),
    ),
  ],
  FilaExcel(
    TipoFilaExcel.total,
    _totalesComoCeldas('', 'Total ${r.nombre}', r.totales),
  ),
];

List<Object?> _resumenComoCeldas(String nombre, TotalesPlanillaDetalle t) => [
  nombre,
  t.guardias,
  t.bajas,
  t.diasProgramados,
  t.diasJustificados,
  t.diasDescuento,
  t.diasAPagar,
  t.bruto,
  t.descuento,
  t.neto,
];

/// Hoja "Resumen": una fila por región y el total general.
List<FilaExcel> filasHojaResumen(PlanillaAgrupada p) => [
  const FilaExcel(TipoFilaExcel.encabezado, columnasResumen),
  for (final r in p.regiones)
    FilaExcel(TipoFilaExcel.guardia, _resumenComoCeldas(r.nombre, r.totales)),
  FilaExcel(TipoFilaExcel.total, _resumenComoCeldas('Total general', p.total)),
];

/// Nombre de hoja válido en Excel: sin []:*?/\, máximo 31 caracteres, no
/// repetido (ni "Resumen").
String nombreHojaExcel(String nombre, Set<String> usados) {
  var base = nombre.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ').trim();
  if (base.isEmpty) base = 'Región';
  if (base.length > 31) base = base.substring(0, 31).trim();
  var n = base;
  var i = 2;
  while (usados.contains(n.toLowerCase()) || n.toLowerCase() == 'resumen') {
    final sufijo = ' ($i)';
    n = '${base.length + sufijo.length > 31 ? base.substring(0, 31 - sufijo.length) : base}$sufijo';
    i++;
  }
  usados.add(n.toLowerCase());
  return n;
}

// ---------- Servicio ----------

class PlanillaDetalleService {
  const PlanillaDetalleService();

  Future<List<FilaPlanilla>> detalle({
    required String desde,
    required String hasta,
    String? regionId,
  }) async {
    final filas = await supabase.rpc(
      'planilla_detalle',
      params: {'p_desde': desde, 'p_hasta': hasta, 'p_region_id': ?regionId},
    );
    return [
      for (final f in filas as List)
        FilaPlanilla.desdeFila(Map<String, dynamic>.from(f as Map)),
    ];
  }

  /// IRREVERSIBLE. Errores del servidor tal cual.
  Future<String> cerrar(String desde, String hasta) async {
    final id = await supabase.rpc(
      'cerrar_planilla',
      params: {'p_desde': desde, 'p_hasta': hasta},
    );
    return '$id';
  }

  /// Regiones para el selector (id, nombre) desde la tabla regiones.
  Future<List<({String id, String nombre})>> regiones() async {
    final filas = await supabase
        .from('regiones')
        .select('id, nombre')
        .order('nombre', ascending: true);
    return [
      for (final f in filas) (id: '${f['id']}', nombre: '${f['nombre']}'),
    ];
  }
}

int _entero(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

double? _decimalONulo(Object? v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

String? _fecha(Object? v) {
  final s = '${v ?? ''}'.trim();
  if (s.isEmpty || s == 'null') return null;
  return s.length >= 10 ? s.substring(0, 10) : s;
}

String? _textoONulo(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}
