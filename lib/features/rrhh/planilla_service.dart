// lib/features/rrhh/planilla_service.dart
// Salarios diarios, impacto en el pago y planilla quincenal.
// El cálculo oficial lo hace el servidor (calcular_planilla); la app solo
// muestra, ayuda con validaciones y avisa. Es un "Cálculo de referencia":
// no incluye horas extra, séptimo día, IHSS, RAP ni impuestos.
import '../../core/fecha_honduras.dart';
import '../../core/supabase.dart';
import 'rrhh_service.dart';

const reglaPlanilla =
    'Pago quincenal con salario diario. Días a pagar = días programados − '
    'días de descuento. Se descuenta UN día por fecha en que el guardia tenga '
    'ausencia, salida antes de tiempo o tardanza no compensada (aunque tenga '
    'varias cosas el mismo día). Los días sin registro cuentan como '
    'trabajados. No incluye horas extra, séptimo día, IHSS, RAP ni impuestos.';

const salarioMaximo = 100000;

// ---------- Formato y validación ----------

/// Lempiras con separador de miles y 2 decimales: "L 1,234.56".
String formatoLempiras(num valor) {
  final negativo = valor < 0;
  final centavos = (valor.abs() * 100).round();
  final enteros = (centavos ~/ 100).toString();
  final dec = (centavos % 100).toString().padLeft(2, '0');
  final buf = StringBuffer();
  for (var i = 0; i < enteros.length; i++) {
    if (i > 0 && (enteros.length - i) % 3 == 0) buf.write(',');
    buf.write(enteros[i]);
  }
  return '${negativo ? '-' : ''}L $buf.$dec';
}

/// Convierte el texto del formulario en salario (acepta "1,234.50").
double? leerSalario(String texto) =>
    double.tryParse(texto.trim().replaceAll(',', '').replaceAll('L', ''));

/// Salario diario: mayor que 0, menor que 100,000 y hasta 2 decimales.
String? validarSalario(String texto) {
  final limpio = texto.trim().replaceAll(',', '').replaceAll('L', '').trim();
  final v = double.tryParse(limpio);
  if (v == null) return 'Escribe el salario diario (por ejemplo 450.00).';
  if (v <= 0) return 'El salario debe ser mayor que 0.';
  if (v >= salarioMaximo) return 'El salario debe ser menor que L 100,000.00.';
  final partes = limpio.split('.');
  if (partes.length == 2 && partes[1].length > 2) {
    return 'Usa máximo 2 decimales.';
  }
  return null;
}

// ---------- Salarios ----------

class SalarioGuardia {
  final String guardiaId;
  final double salarioDiario;
  final String vigenteDesde; // yyyy-MM-dd
  final DateTime? creadoEn;

  const SalarioGuardia({
    required this.guardiaId,
    required this.salarioDiario,
    required this.vigenteDesde,
    required this.creadoEn,
  });
}

/// El salario vigente en `fecha`: el de vigente_desde <= fecha más reciente.
SalarioGuardia? salarioVigente(List<SalarioGuardia> historial, String fecha) {
  SalarioGuardia? mejor;
  for (final s in historial) {
    if (s.vigenteDesde.compareTo(fecha) > 0) continue;
    if (mejor == null || s.vigenteDesde.compareTo(mejor.vigenteDesde) > 0) {
      mejor = s;
    }
  }
  return mejor;
}

class GuardiaSalario {
  final String guardiaId;
  final String nombre;
  final SalarioGuardia? vigente; // null = sin salario

  const GuardiaSalario({
    required this.guardiaId,
    required this.nombre,
    required this.vigente,
  });
}

/// Sin salario primero; luego por nombre.
List<GuardiaSalario> ordenarGuardiasSalario(List<GuardiaSalario> lista) =>
    [...lista]..sort((a, b) {
      final sa = a.vigente == null ? 0 : 1;
      final sb = b.vigente == null ? 0 : 1;
      return sa != sb ? sa.compareTo(sb) : a.nombre.compareTo(b.nombre);
    });

// ---------- Impacto en el pago ----------

enum CausaDescuento { tardanza, ausencia, salidaAnticipada }

/// ¿La propia asistencia ya genera descuento ese día por OTRA causa?
/// (por ejemplo, una tardanza que además tiene salida anticipada).
bool otraCausaEnLaMismaAsistencia(AsistenciaRrhh a, CausaDescuento causa) =>
    switch (causa) {
      CausaDescuento.tardanza => a.salidaAnticipada,
      CausaDescuento.ausencia => a.salidaAnticipada,
      CausaDescuento.salidaAnticipada =>
        a.estado == 'no_asistio' ||
            (a.estado == 'tardo' && a.tardanzaCompensada == false),
    };

class ImpactoPago {
  final double? salarioDiario; // null = sin salario fijado
  final String? vigenteDesde;
  final bool yaHayDescuentoEsaFecha;

  const ImpactoPago({
    required this.salarioDiario,
    required this.vigenteDesde,
    required this.yaHayDescuentoEsaFecha,
  });

  bool get sinSalario => salarioDiario == null;

  /// Un día de salario (lo que vale el descuento).
  double? get valorDia => salarioDiario;

  /// Lo que de verdad cambiaría el neto: 0 si ya se descontaba ese día.
  double? get descuentoAdicional => salarioDiario == null
      ? null
      : (yaHayDescuentoEsaFecha ? 0 : salarioDiario);
}

// ---------- Quincenas ----------

/// Último día del mes (28, 29, 30 o 31).
int finDeMes(int anio, int mes) => DateTime.utc(anio, mes + 1, 0).day;

class Quincena {
  final int anio;
  final int mes;
  final bool primera; // true = 1–15, false = 16–fin

  const Quincena(this.anio, this.mes, this.primera);

  /// Quincena que contiene la fecha "yyyy-MM-dd".
  factory Quincena.deFecha(String fecha) {
    final d = DateTime.parse(fecha);
    return Quincena(d.year, d.month, d.day <= 15);
  }

  String get desde => '$anio-${_dos(mes)}-${primera ? '01' : '16'}';
  String get hasta =>
      '$anio-${_dos(mes)}-${primera ? '15' : _dos(finDeMes(anio, mes))}';

  Quincena conPrimera(bool p) => Quincena(anio, mes, p);

  /// Mismo tramo (1–15 o 16–fin) en el mes anterior/siguiente.
  Quincena mesAnterior() => mes == 1
      ? Quincena(anio - 1, 12, primera)
      : Quincena(anio, mes - 1, primera);
  Quincena mesSiguiente() => mes == 12
      ? Quincena(anio + 1, 1, primera)
      : Quincena(anio, mes + 1, primera);

  String get mesTexto => '${_meses[mes - 1]} $anio';
  String get texto =>
      '${primera ? '1' : '16'}–${primera ? 15 : finDeMes(anio, mes)} '
      '${_meses[mes - 1]} $anio';

  @override
  bool operator ==(Object other) =>
      other is Quincena &&
      other.anio == anio &&
      other.mes == mes &&
      other.primera == primera;

  @override
  int get hashCode => Object.hash(anio, mes, primera);

  static const _meses = [
    'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', //
    'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
  ];

  static String _dos(int n) => n.toString().padLeft(2, '0');
}

// ---------- Planilla ----------

class LineaPlanilla {
  final String guardiaId;
  final String nombre;
  final int diasProgramados;
  final int diasVerificados;
  final int ausencias;
  final int salidasAnticipadas;
  final int tardanzasNoCompensadas;
  final int? tardanzasPendientes; // solo en el cálculo (no en lo cerrado)
  final int diasDescuento;
  final double? salarioDiario; // null/0 = sin salario
  final double bruto;
  final double descuento;
  final double neto;

  const LineaPlanilla({
    required this.guardiaId,
    required this.nombre,
    required this.diasProgramados,
    required this.diasVerificados,
    required this.ausencias,
    required this.salidasAnticipadas,
    required this.tardanzasNoCompensadas,
    required this.tardanzasPendientes,
    required this.diasDescuento,
    required this.salarioDiario,
    required this.bruto,
    required this.descuento,
    required this.neto,
  });

  bool get sinSalario => salarioDiario == null || salarioDiario! <= 0;
  int get diasAPagar => diasProgramados - diasDescuento;

  factory LineaPlanilla.desdeFila(Map<String, dynamic> f) => LineaPlanilla(
    guardiaId: '${f['guardia_id']}',
    nombre: '${f['nombre_completo'] ?? ''}',
    diasProgramados: _entero(f['dias_programados']),
    diasVerificados: _entero(f['dias_verificados']),
    ausencias: _entero(f['ausencias']),
    salidasAnticipadas: _entero(f['salidas_anticipadas']),
    tardanzasNoCompensadas: _entero(f['tardanzas_no_compensadas']),
    tardanzasPendientes: f.containsKey('tardanzas_pendientes')
        ? _entero(f['tardanzas_pendientes'])
        : null,
    diasDescuento: _entero(f['dias_descuento']),
    salarioDiario: _decimalONulo(f['salario_diario']),
    bruto: _decimalONulo(f['bruto']) ?? 0,
    descuento: _decimalONulo(f['descuento']) ?? 0,
    neto: _decimalONulo(f['neto']) ?? 0,
  );
}

class TotalesPlanilla {
  final int guardias;
  final int diasDescuento;
  final int tardanzasPendientes;
  final int sinSalario;
  final double bruto;
  final double descuento;
  final double neto;

  const TotalesPlanilla({
    required this.guardias,
    required this.diasDescuento,
    required this.tardanzasPendientes,
    required this.sinSalario,
    required this.bruto,
    required this.descuento,
    required this.neto,
  });

  /// Solo se puede cerrar con líneas, sin pendientes y todos con salario.
  bool get sePuedeCerrar =>
      guardias > 0 && tardanzasPendientes == 0 && sinSalario == 0;
}

TotalesPlanilla totalesPlanilla(List<LineaPlanilla> lineas) => TotalesPlanilla(
  guardias: lineas.length,
  diasDescuento: lineas.fold(0, (s, l) => s + l.diasDescuento),
  tardanzasPendientes: lineas.fold(
    0,
    (s, l) => s + (l.tardanzasPendientes ?? 0),
  ),
  sinSalario: lineas.where((l) => l.sinSalario).length,
  bruto: lineas.fold(0.0, (s, l) => s + l.bruto),
  descuento: lineas.fold(0.0, (s, l) => s + l.descuento),
  neto: lineas.fold(0.0, (s, l) => s + l.neto),
);

class PlanillaCerrada {
  final String id;
  final String desde;
  final String hasta;
  final DateTime? cerradaEn;

  const PlanillaCerrada({
    required this.id,
    required this.desde,
    required this.hasta,
    required this.cerradaEn,
  });
}

int _entero(Object? v) =>
    v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;

double? _decimalONulo(Object? v) =>
    v == null ? null : (v is num ? v.toDouble() : double.tryParse('$v'));

// ---------- Servicio ----------

class PlanillaService {
  const PlanillaService();

  static const _colSalario =
      'guardia_id, salario_diario, vigente_desde, creado_en';

  SalarioGuardia _salario(Map<String, dynamic> f) => SalarioGuardia(
    guardiaId: '${f['guardia_id']}',
    salarioDiario: _decimalONulo(f['salario_diario']) ?? 0,
    vigenteDesde: '${f['vigente_desde']}',
    creadoEn: f['creado_en'] == null
        ? null
        : DateTime.tryParse('${f['creado_en']}')?.toUtc(),
  );

  /// Historial de salarios del guardia, el más reciente arriba.
  Future<List<SalarioGuardia>> historialSalarios(String guardiaId) async {
    final filas = await supabase
        .from('guardia_salarios')
        .select(_colSalario)
        .eq('guardia_id', guardiaId)
        .order('vigente_desde', ascending: false);
    return [for (final f in filas) _salario(f)];
  }

  /// Impacto de descontar un día al guardia en `fecha` por `causa`.
  Future<ImpactoPago> impacto({
    required AsistenciaRrhh asistencia,
    required CausaDescuento causa,
  }) async {
    final a = asistencia;
    final salario = await supabase
        .from('guardia_salarios')
        .select(_colSalario)
        .eq('guardia_id', a.guardiaId)
        .lte('vigente_desde', a.fecha)
        .order('vigente_desde', ascending: false)
        .limit(1)
        .maybeSingle();
    // Otras asistencias del mismo guardia y fecha que ya descuentan.
    final otras = await supabase
        .from('asistencias')
        .select('id')
        .eq('guardia_id', a.guardiaId)
        .eq('fecha', a.fecha)
        .neq('id', a.id)
        .or(
          'estado.eq.no_asistio,salida_anticipada.is.true,'
          'and(estado.eq.tardo,tardanza_compensada.is.false)',
        )
        .limit(1);
    final s = salario == null ? null : _salario(salario);
    return ImpactoPago(
      salarioDiario: s?.salarioDiario,
      vigenteDesde: s?.vigenteDesde,
      yaHayDescuentoEsaFecha:
          otras.isNotEmpty || otraCausaEnLaMismaAsistencia(a, causa),
    );
  }

  /// Guardias activos con su salario vigente hoy, sin salario primero.
  Future<ConAvisos<List<GuardiaSalario>>> guardiasConSalario() async {
    final guardias = await supabase
        .from('guardias')
        .select('id, nombre_completo')
        .eq('activo', true)
        .order('nombre_completo', ascending: true);
    final avisos = <String>[];
    if (guardias.isEmpty) {
      avisos.add(
        'El servidor no devolvió guardias activos (tabla "guardias"). Si sí '
        'existen, puede faltar un permiso de lectura (RLS) para este rol.',
      );
    }
    final ids = [for (final g in guardias) '${g['id']}'];
    final salarios = ids.isEmpty
        ? const <Map<String, dynamic>>[]
        : await supabase
              .from('guardia_salarios')
              .select(_colSalario)
              .inFilter('guardia_id', ids);
    final porGuardia = <String, List<SalarioGuardia>>{};
    for (final f in salarios) {
      final s = _salario(f);
      (porGuardia[s.guardiaId] ??= []).add(s);
    }
    final hoy = hoyHonduras();
    final lista = [
      for (final g in guardias)
        GuardiaSalario(
          guardiaId: '${g['id']}',
          nombre: '${g['nombre_completo'] ?? ''}',
          vigente: salarioVigente(porGuardia['${g['id']}'] ?? const [], hoy),
        ),
    ];
    return ConAvisos(ordenarGuardiasSalario(lista), avisos);
  }

  /// SOLO rrhh. `vigenteDesde` null = el servidor usa su valor por defecto.
  Future<String> fijarSalario({
    required String guardiaId,
    required double salario,
    String? vigenteDesde,
  }) async {
    final id = await supabase.rpc(
      'fijar_salario',
      params: {
        'p_guardia_id': guardiaId,
        'p_salario': salario,
        'p_vigente_desde': ?vigenteDesde,
      },
    );
    return '$id';
  }

  Future<List<LineaPlanilla>> calcularPlanilla(Quincena q) async {
    final filas = await supabase.rpc(
      'calcular_planilla',
      params: {'p_desde': q.desde, 'p_hasta': q.hasta},
    );
    final lista = [
      for (final f in (filas as List).cast<Map<String, dynamic>>())
        LineaPlanilla.desdeFila(f),
    ]..sort((a, b) => a.nombre.compareTo(b.nombre));
    return lista;
  }

  /// SOLO rrhh. IRREVERSIBLE.
  Future<String> cerrarPlanilla(Quincena q) async {
    final id = await supabase.rpc(
      'cerrar_planilla',
      params: {'p_desde': q.desde, 'p_hasta': q.hasta},
    );
    return '$id';
  }

  Future<List<PlanillaCerrada>> planillasCerradas() async {
    final filas = await supabase
        .from('planillas')
        .select('id, desde, hasta, cerrada_en')
        .order('desde', ascending: false);
    return [
      for (final f in filas)
        PlanillaCerrada(
          id: '${f['id']}',
          desde: '${f['desde']}',
          hasta: '${f['hasta']}',
          cerradaEn: f['cerrada_en'] == null
              ? null
              : DateTime.tryParse('${f['cerrada_en']}')?.toUtc(),
        ),
    ];
  }

  Future<List<LineaPlanilla>> lineasDePlanilla(String planillaId) async {
    final filas = await supabase
        .from('planilla_lineas')
        .select(
          'guardia_id, nombre_completo, dias_programados, dias_verificados, '
          'ausencias, salidas_anticipadas, tardanzas_no_compensadas, '
          'dias_descuento, salario_diario, bruto, descuento, neto',
        )
        .eq('planilla_id', planillaId)
        .order('nombre_completo', ascending: true);
    return [for (final f in filas) LineaPlanilla.desdeFila(f)];
  }
}
