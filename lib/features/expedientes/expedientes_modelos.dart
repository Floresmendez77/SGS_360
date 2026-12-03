// lib/features/expedientes/expedientes_modelos.dart
// Modelos y lógica pura de expedientes y alertas de documentos (Paso 16,
// migración 013): estados con su texto y tono, máscaras de cuentas y DNI,
// validaciones del formulario y del archivo, agrupación por región y el
// mensaje para avisar al jefe regional por WhatsApp o correo.
import '../../core/fecha_honduras.dart';
import '../guardias/guardias_logica.dart' show normalizarDni;

// ---------- Roles ----------

/// Puede ver y editar expedientes (cuentas y DNI completos).
bool puedeEditarExpedientes(String rol) => rol == 'rrhh';

/// Puede abrir expedientes (rrhh edita, administracion solo lee).
bool puedeVerExpedientes(String rol) =>
    rol == 'rrhh' || rol == 'administracion';

// ---------- Estados ----------

/// Tono de color de un estado. El texto y el ícono siempre acompañan al
/// color (no se depende solo del color).
enum TonoDocumento { verde, amarillo, naranja, rojo, azul, gris }

const estadosDocumento = [
  'ok',
  'por_vencer',
  'vencido',
  'faltante',
  'pendiente',
  'opcional',
];

TonoDocumento tonoEstado(String estado) => switch (estado) {
  'ok' => TonoDocumento.verde,
  'por_vencer' => TonoDocumento.amarillo,
  'vencido' => TonoDocumento.rojo,
  'faltante' => TonoDocumento.naranja,
  'pendiente' => TonoDocumento.azul,
  _ => TonoDocumento.gris,
};

/// Nombre corto del estado para el chip.
String nombreEstado(String estado) => switch (estado) {
  'ok' => 'Al día',
  'por_vencer' => 'Por vencer',
  'vencido' => 'Vencido',
  'faltante' => 'Faltante',
  'pendiente' => 'Pendiente',
  'opcional' => 'Opcional',
  _ => estado,
};

/// "1 guardia", "3 guardias".
String contar(int n, String singular, String plural) =>
    '$n ${n == 1 ? singular : plural}';

String _dias(int n) => n == 1 ? '1 día' : '$n días';

/// Detalle del estado de un documento del expediente.
String detalleEstado(DocumentoExpediente d) {
  final dias = d.dias;
  switch (d.estado) {
    case 'ok':
      return d.fechaVencimiento != null
          ? 'Vigente hasta ${fechaCorta(d.fechaVencimiento!)}'
          : 'Entregado';
    case 'por_vencer':
      return _textoVence(dias, d.fechaVencimiento);
    case 'vencido':
      return dias != null && dias < 0
          ? 'Vencido hace ${_dias(-dias)}'
          : 'Vencido';
    case 'faltante':
      return dias != null && dias > 0
          ? 'No entregado (${_dias(dias)} de retraso)'
          : 'No entregado';
    case 'pendiente':
      return dias != null && dias < 0
          ? 'Aún en plazo (quedan ${_dias(-dias)})'
          : 'Aún dentro del plazo de entrega';
    case 'opcional':
      return d.entregado ? 'Entregado' : 'No obligatorio';
  }
  return nombreEstado(d.estado);
}

String _textoVence(int? dias, String? fecha) {
  if (dias == null) {
    return fecha != null ? 'Vence el ${fechaCorta(fecha)}' : 'Por vencer';
  }
  if (dias <= 0) return 'Vence hoy';
  if (dias == 1) return 'Vence mañana';
  return 'Vence en ${_dias(dias)}';
}

/// Texto del chip de una alerta: "Penales vencido hace 12 días",
/// "Falta Perfil (3 días de retraso)", "Penales vence en 5 días".
String textoAlerta(AlertaDocumento a) {
  final dias = a.dias;
  switch (a.problema) {
    case 'vencido':
      return dias != null && dias < 0
          ? '${a.tipoNombre} vencido hace ${_dias(-dias)}'
          : '${a.tipoNombre} vencido';
    case 'faltante':
      return dias != null && dias > 0
          ? 'Falta ${a.tipoNombre} (${_dias(dias)} de retraso)'
          : 'Falta ${a.tipoNombre}';
    case 'por_vencer':
      final v = _textoVence(dias, a.fechaVencimiento);
      return '${a.tipoNombre} ${v[0].toLowerCase()}${v.substring(1)}';
  }
  return '${a.tipoNombre}: ${a.problema}';
}

/// Texto corto para el mensaje al jefe regional: "Penales vencido",
/// "falta Perfil", "Penales vence el 15/12/2026".
String textoAlertaMensaje(AlertaDocumento a) => switch (a.problema) {
  'vencido' => '${a.tipoNombre} vencido',
  'faltante' => 'falta ${a.tipoNombre}',
  'por_vencer' =>
    a.fechaVencimiento != null
        ? '${a.tipoNombre} vence el ${fechaCorta(a.fechaVencimiento!)}'
        : '${a.tipoNombre} por vencer',
  _ => a.tipoNombre,
};

const _ordenProblema = {'vencido': 0, 'faltante': 1, 'por_vencer': 2};

int _compararAlertas(AlertaDocumento a, AlertaDocumento b) {
  final c = (_ordenProblema[a.problema] ?? 9).compareTo(
    _ordenProblema[b.problema] ?? 9,
  );
  return c != 0 ? c : a.tipoNombre.compareTo(b.tipoNombre);
}

// ---------- Máscaras y validaciones ----------

/// "1234567890" → "****7890". Vacío → "".
String enmascarar(String? valor) {
  final v = (valor ?? '').replaceAll(RegExp(r'[\s-]'), '');
  if (v.isEmpty) return '';
  if (v.length <= 4) return '****';
  return '****${v.substring(v.length - 4)}';
}

String soloDigitos(String texto) => texto.replaceAll(RegExp(r'\D'), '');

/// Cuenta bancaria opcional: solo dígitos.
String? validarCuenta(String texto) {
  final t = texto.trim();
  if (t.isEmpty) return null;
  if (!RegExp(r'^\d+$').hasMatch(t)) {
    return 'La cuenta solo puede tener números.';
  }
  if (t.length < 6) return 'La cuenta parece incompleta.';
  return null;
}

/// DNI del reemplazo opcional: 13 dígitos si se escribe.
String? validarDniReemplazo(String texto) {
  final dni = normalizarDni(texto);
  if (dni.isEmpty) return null;
  if (!RegExp(r'^\d+$').hasMatch(dni)) {
    return 'El DNI solo puede tener números y guiones.';
  }
  if (dni.length != 13) return 'El DNI debe tener 13 dígitos.';
  return null;
}

/// Nombre y DNI del reemplazo van juntos: los dos o ninguno.
Map<String, String> validarReemplazo(String nombre, String dni) {
  final errores = <String, String>{};
  final n = nombre.trim();
  final d = normalizarDni(dni);
  final eDni = validarDniReemplazo(d);
  if (eDni != null) errores['dni'] = eDni;
  if (n.isEmpty && d.isNotEmpty) {
    errores['nombre'] = 'Escribe el nombre de la persona reemplazada.';
  }
  if (n.isNotEmpty && d.isEmpty) {
    errores['dni'] = 'Escribe el DNI de la persona reemplazada.';
  }
  return errores;
}

/// Fechas del paso 1 (todas opcionales). Devuelve el primer error o null.
String? validarFechasGenerales({
  String? nacimiento,
  String? ingreso,
  required String hoy,
}) {
  if (nacimiento != null && nacimiento.compareTo(hoy) > 0) {
    return 'La fecha de nacimiento no puede ser futura.';
  }
  if (ingreso != null &&
      nacimiento != null &&
      ingreso.compareTo(nacimiento) <= 0) {
    return 'La fecha de ingreso debe ser posterior al nacimiento.';
  }
  return null;
}

/// Fecha de emisión del documento: obligatoria si el tipo tiene vigencia, y
/// nunca futura.
String? validarFechaEmision(
  String? fecha, {
  required int? vigenciaMeses,
  required String hoy,
}) {
  if (fecha == null || fecha.isEmpty) {
    return vigenciaMeses != null
        ? 'Este documento vence: escribe la fecha de emisión.'
        : null;
  }
  if (fecha.compareTo(hoy) > 0) {
    return 'La fecha de emisión no puede ser futura.';
  }
  return null;
}

/// Vencimiento estimado (para mostrar): emisión + meses, recortado al último
/// día del mes como lo hace Postgres. La fecha oficial la da el servidor.
String? vencimientoCalculado(String? emision, int? vigenciaMeses) {
  if (emision == null || emision.isEmpty || vigenciaMeses == null) return null;
  final d = DateTime.parse(emision);
  final mesTotal = d.month - 1 + vigenciaMeses;
  final anio = d.year + mesTotal ~/ 12;
  final mes = mesTotal % 12 + 1;
  final ultimo = DateTime.utc(anio, mes + 1, 0).day;
  final dia = d.day > ultimo ? ultimo : d.day;
  return textoDeFecha(DateTime.utc(anio, mes, dia));
}

/// Texto de la vigencia de un tipo: "12 meses", "Sin vigencia".
String textoVigencia(int? meses) => switch (meses) {
  null => 'Sin vigencia',
  1 => '1 mes',
  _ => '$meses meses',
};

// ---------- Archivos ----------

const maxBytesArchivo = 5 * 1024 * 1024;
const bucketExpedientes = 'expedientes';

/// Extensión normalizada (pdf, jpg o png) o null si no se acepta.
String? extensionArchivo(String nombre) {
  final i = nombre.lastIndexOf('.');
  if (i < 0) return null;
  final ext = nombre.substring(i + 1).toLowerCase();
  return switch (ext) {
    'pdf' => 'pdf',
    'jpg' || 'jpeg' => 'jpg',
    'png' => 'png',
    _ => null,
  };
}

String tipoContenido(String ext) => switch (ext) {
  'pdf' => 'application/pdf',
  'png' => 'image/png',
  _ => 'image/jpeg',
};

/// Valida el archivo antes de subirlo. Devuelve el error o null.
String? validarArchivo(String nombre, int bytes) {
  if (extensionArchivo(nombre) == null) {
    return 'Solo se aceptan archivos PDF, JPG o PNG.';
  }
  if (bytes <= 0) return 'El archivo está vacío.';
  if (bytes > maxBytesArchivo) {
    return 'El archivo pesa más de 5 MB. Elige uno más liviano.';
  }
  return null;
}

/// `<empresa_id>/<guardia_id>/<codigo_del_tipo>-<uuid>.<ext>`.
String rutaDocumento({
  required String empresaId,
  required String guardiaId,
  required String codigoTipo,
  required String uuid,
  required String ext,
}) => '$empresaId/$guardiaId/$codigoTipo-$uuid.$ext';

// ---------- Modelos ----------

class TipoDocumento {
  final String id;
  final String codigo;
  final String nombre;
  final int? vigenciaMeses;
  final bool obligatorio;
  final int orden;
  final bool activo;

  const TipoDocumento({
    required this.id,
    required this.codigo,
    required this.nombre,
    this.vigenciaMeses,
    this.obligatorio = true,
    this.orden = 0,
    this.activo = true,
  });

  factory TipoDocumento.desdeFila(Map<String, dynamic> f) => TipoDocumento(
    id: '${f['id']}',
    codigo: '${f['codigo'] ?? ''}',
    nombre: '${f['nombre'] ?? ''}',
    vigenciaMeses: _enteroONulo(f['vigencia_meses']),
    obligatorio: f['obligatorio'] != false,
    orden: _enteroONulo(f['orden']) ?? 0,
    activo: f['activo'] != false,
  );
}

class DatosExpediente {
  final String? genero;
  final String? fechaNacimiento;
  final String? fechaIngreso;
  final String? tipoPuesto;
  final String? proyecto;
  final String? plazaJefe;
  final String? reemplazoNombre;
  final String? reemplazoDni;
  final String? cuentaBac;
  final String? cuentaFicohsa;
  final String? motivoRenuncia;

  const DatosExpediente({
    this.genero,
    this.fechaNacimiento,
    this.fechaIngreso,
    this.tipoPuesto,
    this.proyecto,
    this.plazaJefe,
    this.reemplazoNombre,
    this.reemplazoDni,
    this.cuentaBac,
    this.cuentaFicohsa,
    this.motivoRenuncia,
  });

  factory DatosExpediente.desdeMapa(Map<String, dynamic> f) => DatosExpediente(
    genero: _textoONulo(f['genero']),
    fechaNacimiento: _fechaONula(f['fecha_nacimiento']),
    fechaIngreso: _fechaONula(f['fecha_ingreso']),
    tipoPuesto: _textoONulo(f['tipo_puesto']),
    proyecto: _textoONulo(f['proyecto']),
    plazaJefe: _textoONulo(f['plaza_jefe']),
    reemplazoNombre: _textoONulo(f['reemplazo_nombre']),
    reemplazoDni: _textoONulo(f['reemplazo_dni']),
    cuentaBac: _textoONulo(f['cuenta_bac']),
    cuentaFicohsa: _textoONulo(f['cuenta_ficohsa']),
    motivoRenuncia: _textoONulo(f['motivo_renuncia']),
  );

  /// Parámetros de guardar_expediente (vacío → null).
  Map<String, dynamic> aParametros(String guardiaId) => {
    'p_guardia_id': guardiaId,
    'p_genero': _nulo(genero),
    'p_fecha_nacimiento': _nulo(fechaNacimiento),
    'p_fecha_ingreso': _nulo(fechaIngreso),
    'p_tipo_puesto': _nulo(tipoPuesto),
    'p_proyecto': _nulo(proyecto),
    'p_plaza_jefe': _nulo(plazaJefe),
    'p_reemplazo_nombre': _nulo(reemplazoNombre),
    'p_reemplazo_dni': _nulo(
      reemplazoDni == null ? null : normalizarDni(reemplazoDni!),
    ),
    'p_cuenta_bac': _nulo(cuentaBac),
    'p_cuenta_ficohsa': _nulo(cuentaFicohsa),
    'p_motivo_renuncia': _nulo(motivoRenuncia),
  };
}

// ---------- Banco y tipo de puesto (Paso 17b) ----------

/// Cuentas para pago: BAC, Ficohsa, ambas o ninguna. Se guarda en
/// cuenta_bac y cuenta_ficohsa (sin columnas nuevas).
enum BancoPago { bac, ficohsa, ambos, sinCuenta }

String nombreBanco(BancoPago b) => switch (b) {
  BancoPago.bac => 'BAC',
  BancoPago.ficohsa => 'Ficohsa',
  BancoPago.ambos => 'Ambos',
  BancoPago.sinCuenta => 'Sin cuenta',
};

BancoPago bancoDe(String? cuentaBac, String? cuentaFicohsa) {
  final bac = (cuentaBac ?? '').trim().isNotEmpty;
  final fic = (cuentaFicohsa ?? '').trim().isNotEmpty;
  if (bac && fic) return BancoPago.ambos;
  if (bac) return BancoPago.bac;
  if (fic) return BancoPago.ficohsa;
  return BancoPago.sinCuenta;
}

bool pideCuentaBac(BancoPago b) => b == BancoPago.bac || b == BancoPago.ambos;
bool pideCuentaFicohsa(BancoPago b) =>
    b == BancoPago.ficohsa || b == BancoPago.ambos;

/// Las cuentas del banco elegido son obligatorias. Devuelve
/// {'bac': error, 'ficohsa': error}.
Map<String, String> validarCuentasBanco(
  BancoPago banco,
  String bac,
  String ficohsa,
) {
  final e = <String, String>{};
  String? revisar(String texto) => texto.trim().isEmpty
      ? 'Escribe el número de cuenta.'
      : validarCuenta(texto);
  if (pideCuentaBac(banco)) {
    final x = revisar(bac);
    if (x != null) e['bac'] = x;
  }
  if (pideCuentaFicohsa(banco)) {
    final x = revisar(ficohsa);
    if (x != null) e['ficohsa'] = x;
  }
  return e;
}

/// Opciones del desplegable "Tipo de puesto". Un valor guardado antes que
/// no esté aquí se conserva y se muestra igual.
const tiposPuesto = [
  'Fijo',
  'Relevista',
  'Volante',
  'Temporal',
  'Escolta',
  'Supervisor',
];

/// Opciones para el desplegable, incluyendo el valor actual si es otro.
List<String> opcionesTipoPuesto(String? actual) {
  final a = (actual ?? '').trim();
  return [...tiposPuesto, if (a.isNotEmpty && !tiposPuesto.contains(a)) a];
}

String nombreGenero(String? g) => switch (g) {
  'masculino' => 'Masculino',
  'femenino' => 'Femenino',
  _ => 'Sin dato',
};

class DocumentoExpediente {
  final String tipoId;
  final String codigo;
  final String nombre;
  final bool obligatorio;
  final int? vigenciaMeses;
  final bool entregado;
  final String? fechaEmision;
  final String? fechaVencimiento;
  final String? archivoRuta;
  final String estado;
  final int? dias;

  const DocumentoExpediente({
    required this.tipoId,
    required this.codigo,
    required this.nombre,
    this.obligatorio = true,
    this.vigenciaMeses,
    this.entregado = false,
    this.fechaEmision,
    this.fechaVencimiento,
    this.archivoRuta,
    required this.estado,
    this.dias,
  });

  factory DocumentoExpediente.desdeMapa(Map<String, dynamic> f) =>
      DocumentoExpediente(
        tipoId: '${f['tipo_id']}',
        codigo: '${f['codigo'] ?? ''}',
        nombre: '${f['nombre'] ?? ''}',
        obligatorio: f['obligatorio'] != false,
        vigenciaMeses: _enteroONulo(f['vigencia_meses']),
        entregado: f['entregado'] == true,
        fechaEmision: _fechaONula(f['fecha_emision']),
        fechaVencimiento: _fechaONula(f['fecha_vencimiento']),
        archivoRuta: _textoONulo(f['archivo_ruta']),
        estado: '${f['estado'] ?? ''}',
        dias: _enteroONulo(f['dias']),
      );

  bool get tieneArchivo => archivoRuta != null;
}

class Expediente {
  final String guardiaId;
  final String nombre;
  final String codigoCarnet;
  final bool activo;
  final DatosExpediente? datos;
  final List<DocumentoExpediente> documentos;

  const Expediente({
    required this.guardiaId,
    required this.nombre,
    required this.codigoCarnet,
    this.activo = true,
    this.datos,
    this.documentos = const [],
  });

  factory Expediente.desdeJson(Map<String, dynamic> j) {
    final g = Map<String, dynamic>.from((j['guardia'] as Map?) ?? const {});
    final datos = j['datos'];
    return Expediente(
      guardiaId: '${g['id'] ?? ''}',
      nombre: '${g['nombre'] ?? '(nombre no disponible)'}',
      codigoCarnet: '${g['codigo_carnet'] ?? ''}',
      activo: g['activo'] != false,
      datos: datos is Map
          ? DatosExpediente.desdeMapa(Map<String, dynamic>.from(datos))
          : null,
      documentos: [
        for (final d in (j['documentos'] as List?) ?? const [])
          DocumentoExpediente.desdeMapa(Map<String, dynamic>.from(d as Map)),
      ],
    );
  }

  int get docsObligatorios => documentos.where((d) => d.obligatorio).length;
  int get docsAlDia =>
      documentos.where((d) => d.obligatorio && d.estado == 'ok').length;
}

class AlertaDocumento {
  final String guardiaId;
  final String guardiaNombre;
  final String codigoCarnet;
  final String? regionId;
  final String regionNombre;
  final String? puestoId;
  final String puestoNombre;
  final String tipoId;
  final String tipoNombre;
  final String problema;
  final String? fechaVencimiento;
  final int? dias;

  const AlertaDocumento({
    required this.guardiaId,
    required this.guardiaNombre,
    this.codigoCarnet = '',
    this.regionId,
    this.regionNombre = 'Sin región',
    this.puestoId,
    this.puestoNombre = 'Sin puesto',
    this.tipoId = '',
    required this.tipoNombre,
    required this.problema,
    this.fechaVencimiento,
    this.dias,
  });

  factory AlertaDocumento.desdeFila(Map<String, dynamic> f) => AlertaDocumento(
    guardiaId: '${f['guardia_id']}',
    guardiaNombre: _textoONulo(f['guardia_nombre']) ?? '(nombre no disponible)',
    codigoCarnet: '${f['codigo_carnet'] ?? ''}',
    regionId: _textoONulo(f['region_id']),
    regionNombre: _textoONulo(f['region_nombre']) ?? 'Sin región',
    puestoId: _textoONulo(f['puesto_id']),
    puestoNombre: _textoONulo(f['puesto_nombre']) ?? 'Sin puesto',
    tipoId: '${f['tipo_id'] ?? ''}',
    tipoNombre: _textoONulo(f['tipo_nombre']) ?? 'Documento',
    problema: '${f['problema'] ?? ''}',
    fechaVencimiento: _fechaONula(f['fecha_vencimiento']),
    dias: _enteroONulo(f['dias']),
  );
}

/// Fila de expedientes_listar.
class ResumenExpediente {
  final String guardiaId;
  final String nombre;
  final String codigoCarnet;
  final String? proyecto;
  final String? fechaIngreso;
  final String regionNombre;
  final String puestoNombre;
  final int docsTotal;
  final int docsOk;
  final int faltantes;
  final int vencidos;
  final int porVencer;

  const ResumenExpediente({
    required this.guardiaId,
    required this.nombre,
    this.codigoCarnet = '',
    this.proyecto,
    this.fechaIngreso,
    this.regionNombre = 'Sin región',
    this.puestoNombre = 'Sin puesto',
    this.docsTotal = 0,
    this.docsOk = 0,
    this.faltantes = 0,
    this.vencidos = 0,
    this.porVencer = 0,
  });

  factory ResumenExpediente.desdeFila(Map<String, dynamic> f) =>
      ResumenExpediente(
        guardiaId: '${f['guardia_id']}',
        nombre: _textoONulo(f['nombre']) ?? '(nombre no disponible)',
        codigoCarnet: '${f['codigo_carnet'] ?? ''}',
        proyecto: _textoONulo(f['proyecto']),
        fechaIngreso: _fechaONula(f['fecha_ingreso']),
        regionNombre: _textoONulo(f['region_nombre']) ?? 'Sin región',
        puestoNombre: _textoONulo(f['puesto_nombre']) ?? 'Sin puesto',
        docsTotal: _enteroONulo(f['docs_total']) ?? 0,
        docsOk: _enteroONulo(f['docs_ok']) ?? 0,
        faltantes: _enteroONulo(f['faltantes']) ?? 0,
        vencidos: _enteroONulo(f['vencidos']) ?? 0,
        porVencer: _enteroONulo(f['por_vencer']) ?? 0,
      );

  bool get tienePendientes => faltantes + vencidos + porVencer > 0;
  double get avance => docsTotal == 0 ? 1 : docsOk / docsTotal;
}

// ---------- Agrupación ----------

class TotalesDocumentos {
  final int vencidos;
  final int faltantes;
  final int porVencer;
  final int guardias;

  const TotalesDocumentos({
    this.vencidos = 0,
    this.faltantes = 0,
    this.porVencer = 0,
    this.guardias = 0,
  });

  int get total => vencidos + faltantes + porVencer;
}

TotalesDocumentos totalesDe(Iterable<AlertaDocumento> alertas) {
  var v = 0, f = 0, p = 0;
  final guardias = <String>{};
  for (final a in alertas) {
    guardias.add(a.guardiaId);
    switch (a.problema) {
      case 'vencido':
        v++;
      case 'faltante':
        f++;
      case 'por_vencer':
        p++;
    }
  }
  return TotalesDocumentos(
    vencidos: v,
    faltantes: f,
    porVencer: p,
    guardias: guardias.length,
  );
}

/// Un guardia con sus documentos pendientes.
class GuardiaPendiente {
  final String guardiaId;
  final String nombre;
  final String codigoCarnet;
  final String puestoNombre;
  final String? regionId;
  final String regionNombre;
  final List<AlertaDocumento> alertas;

  const GuardiaPendiente({
    required this.guardiaId,
    required this.nombre,
    required this.codigoCarnet,
    required this.puestoNombre,
    this.regionId,
    required this.regionNombre,
    required this.alertas,
  });

  /// 0 = tiene vencidos, 1 = faltantes, 2 = solo por vencer.
  int get gravedad =>
      alertas.map((a) => _ordenProblema[a.problema] ?? 9).fold(9, _min);
}

int _min(int a, int b) => a < b ? a : b;

class RegionPendientes {
  final String? regionId;
  final String regionNombre;
  final List<GuardiaPendiente> guardias;

  const RegionPendientes({
    this.regionId,
    required this.regionNombre,
    required this.guardias,
  });

  Iterable<AlertaDocumento> get alertas => guardias.expand((g) => g.alertas);
  TotalesDocumentos get totales => totalesDe(alertas);
}

/// Agrupa las alertas por guardia (lo más grave primero, luego por nombre).
List<GuardiaPendiente> agruparPorGuardia(Iterable<AlertaDocumento> alertas) {
  final mapa = <String, List<AlertaDocumento>>{};
  for (final a in alertas) {
    mapa.putIfAbsent(a.guardiaId, () => []).add(a);
  }
  final l = [
    for (final e in mapa.entries)
      GuardiaPendiente(
        guardiaId: e.key,
        nombre: e.value.first.guardiaNombre,
        codigoCarnet: e.value.first.codigoCarnet,
        puestoNombre: e.value.first.puestoNombre,
        regionId: e.value.first.regionId,
        regionNombre: e.value.first.regionNombre,
        alertas: [...e.value]..sort(_compararAlertas),
      ),
  ];
  l.sort((a, b) {
    final c = a.gravedad.compareTo(b.gravedad);
    return c != 0 ? c : a.nombre.compareTo(b.nombre);
  });
  return l;
}

/// Agrupa por región (alfabético; "Sin región" al final) y dentro por
/// guardia.
List<RegionPendientes> agruparPorRegion(Iterable<AlertaDocumento> alertas) {
  final mapa = <String, List<AlertaDocumento>>{};
  for (final a in alertas) {
    mapa.putIfAbsent(a.regionNombre, () => []).add(a);
  }
  final l = [
    for (final e in mapa.entries)
      RegionPendientes(
        regionId: e.value.first.regionId,
        regionNombre: e.key,
        guardias: agruparPorGuardia(e.value),
      ),
  ];
  l.sort((a, b) {
    if ((a.regionId == null) != (b.regionId == null)) {
      return a.regionId == null ? 1 : -1;
    }
    return a.regionNombre.compareTo(b.regionNombre);
  });
  return l;
}

/// Filtra alertas por texto (nombre o carnet), región y problema.
List<AlertaDocumento> filtrarAlertas(
  Iterable<AlertaDocumento> alertas, {
  String buscar = '',
  String? regionNombre,
  String? problema,
}) {
  final q = _sinTildes(buscar.trim().toLowerCase());
  return [
    for (final a in alertas)
      if ((regionNombre == null || a.regionNombre == regionNombre) &&
          (problema == null || a.problema == problema) &&
          (q.isEmpty ||
              _sinTildes(a.guardiaNombre.toLowerCase()).contains(q) ||
              a.codigoCarnet.toLowerCase().contains(q)))
        a,
  ];
}

/// Agrupa resúmenes de expedientes por región.
Map<String, List<ResumenExpediente>> agruparResumenesPorRegion(
  Iterable<ResumenExpediente> l,
) {
  final mapa = <String, List<ResumenExpediente>>{};
  for (final r in l) {
    mapa.putIfAbsent(r.regionNombre, () => []).add(r);
  }
  final claves = mapa.keys.toList()
    ..sort((a, b) {
      if ((a == 'Sin región') != (b == 'Sin región')) {
        return a == 'Sin región' ? 1 : -1;
      }
      return a.compareTo(b);
    });
  return {
    for (final k in claves)
      k: mapa[k]!..sort((a, b) => a.nombre.compareTo(b.nombre)),
  };
}

// ---------- Mensaje al jefe regional ----------

const asuntoCorreoDocumentos = 'Documentos pendientes de guardias';

String _capitalizar(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

String _lineaGuardia(GuardiaPendiente g) {
  final detalle = _capitalizar(g.alertas.map(textoAlertaMensaje).join('; '));
  return '• ${g.nombre} (${g.puestoNombre}): $detalle';
}

/// Mensaje en español agrupado por guardia. Con una sola región se dirige a
/// su jefe regional; con varias, separa por región.
String mensajeAviso(List<RegionPendientes> regiones) {
  final conDatos = [
    for (final r in regiones)
      if (r.guardias.isNotEmpty) r,
  ];
  if (conDatos.isEmpty) {
    return 'Hola. No hay guardias con documentos pendientes.';
  }
  final b = StringBuffer();
  if (conDatos.length == 1) {
    final r = conDatos.first;
    b.write(
      'Hola, jefe regional de ${r.regionNombre}. '
      'Estos guardias tienen documentos pendientes:',
    );
    for (final g in r.guardias) {
      b.write('\n${_lineaGuardia(g)}');
    }
  } else {
    b.write(
      'Hola, jefes regionales. Estos guardias tienen documentos '
      'pendientes:',
    );
    for (final r in conDatos) {
      b.write('\n\n${r.regionNombre}:');
      for (final g in r.guardias) {
        b.write('\n${_lineaGuardia(g)}');
      }
    }
  }
  b.write('\n\nPor favor, ayúdenos a que los entreguen a RRHH.');
  return b.toString();
}

String enlaceWhatsApp(String mensaje) =>
    'https://wa.me/?text=${Uri.encodeComponent(mensaje)}';

String enlaceCorreo(String mensaje) =>
    'mailto:?subject=${Uri.encodeComponent(asuntoCorreoDocumentos)}'
    '&body=${Uri.encodeComponent(mensaje)}';

// ---------- Utilidades ----------

String _sinTildes(String s) => s
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll('ú', 'u')
    .replaceAll('ü', 'u')
    .replaceAll('ñ', 'n');

String? _nulo(String? s) {
  final t = s?.trim() ?? '';
  return t.isEmpty ? null : t;
}

int? _enteroONulo(Object? v) =>
    v == null ? null : (v is num ? v.toInt() : int.tryParse('$v'));

String? _textoONulo(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

String? _fechaONula(Object? v) {
  final s = _textoONulo(v);
  if (s == null) return null;
  return s.length >= 10 ? s.substring(0, 10) : s;
}

// ---------- Exportar (Paso 17) ----------

const encabezadosExcelAlertas = [
  'Guardia',
  'Carnet',
  'Región',
  'Puesto',
  'Documento',
  'Problema',
  'Vence',
  'Detalle',
];

/// Filas del Excel de documentos pendientes (sin cuentas ni DNI).
List<List<Object?>> filasExcelAlertas(Iterable<AlertaDocumento> l) => [
  for (final g in agruparPorRegion(l).expand((r) => r.guardias))
    for (final a in g.alertas)
      [
        a.guardiaNombre,
        a.codigoCarnet,
        a.regionNombre,
        a.puestoNombre,
        a.tipoNombre,
        nombreEstado(a.problema),
        a.fechaVencimiento == null ? '' : fechaCorta(a.fechaVencimiento!),
        textoAlerta(a),
      ],
];
