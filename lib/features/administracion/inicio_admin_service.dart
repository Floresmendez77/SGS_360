// lib/features/administracion/inicio_admin_service.dart
// Carga del "Inicio" de Administración (Paso 17b): todas las funciones
// existentes en paralelo. Si una falla, las demás se muestran igual y la
// tarjeta afectada enseña el error del servidor tal cual.
import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../ausencias/ausencias_service.dart';
import '../bajas/bajas_service.dart';
import '../dotacion/dotacion_service.dart';
import '../expedientes/expedientes_modelos.dart';
import '../expedientes/expedientes_service.dart';
import '../faltas/faltas_service.dart';
import '../reportes_ausencia/reportes_ausencia_service.dart';
import 'inicio_admin_datos.dart';
import 'planilla_detalle_service.dart';

/// Partes del Inicio (para saber cuál falló).
enum ParteInicio {
  planilla,
  bajas,
  faltas,
  ausencias,
  faltantes,
  faltistas,
  reportes,
  alertas,
  expedientes,
}

class DatosInicio {
  final String hoy;
  final String desde;
  final String hasta;
  final List<FilaPlanilla> planilla;
  final List<Baja> bajas;
  final List<FaltaPeriodo> faltas;
  final List<Ausencia> ausencias;
  final List<Faltante> faltantes;
  final List<Faltista> faltistas;
  final List<ReporteAusencia> reportesPendientes;
  final List<AlertaDocumento> alertas;
  final List<ResumenExpediente> expedientes;
  final Map<ParteInicio, String> errores;
  late final Map<String, GuardiaInicio> directorio = armarDirectorio(
    planilla: planilla,
    bajas: bajas,
    expedientes: expedientes,
  );

  DatosInicio({
    required this.hoy,
    required this.desde,
    required this.hasta,
    this.planilla = const [],
    this.bajas = const [],
    this.faltas = const [],
    this.ausencias = const [],
    this.faltantes = const [],
    this.faltistas = const [],
    this.reportesPendientes = const [],
    this.alertas = const [],
    this.expedientes = const [],
    this.errores = const {},
  });

  String? error(ParteInicio p) => errores[p];

  late final TotalesPlanillaDetalle totales = TotalesPlanillaDetalle.de(
    planilla,
  );
  late final List<FilaPlanilla> activos = [
    for (final f in planilla)
      if (!f.deBaja) f,
  ];
  late final List<FilaPlanilla> sinSalarioFijado = sinSalario(planilla);
  late final List<FilaAusenciaFalta> ausenciasFaltas = filasAusenciasFaltas(
    desde: desde,
    hasta: hasta,
    faltas: faltas,
    ausencias: ausencias,
    directorio: directorio,
  );
  late final List<Faltante> puestosConFaltantes = conFaltantes(faltantes);
  late final int faltantesHoy = totalFaltantes(faltantes);
  late final List<GuardiaPendiente> guardiasConPendientes = agruparPorGuardia(
    alertas,
  );
  late final List<ResumenRegionInicio> regiones = resumenPorRegion(
    planilla: planilla,
    bajas: bajas,
    faltas: faltas,
  );

  /// Nombre de la región de faltantes y faltistas (traen solo el id).
  late final Map<String, String> nombreRegion = {
    for (final f in planilla)
      if (f.regionId != null) f.regionId!: f.regionNombre,
    for (final f in faltantes)
      if (f.regionId != null && f.regionNombre != null)
        f.regionId!: f.regionNombre!,
  };
}

class InicioAdminService {
  const InicioAdminService();

  Future<DatosInicio> cargar({
    required String desde,
    required String hasta,
  }) async {
    final hoy = hoyHonduras();
    final errores = <ParteInicio, String>{};
    Future<List<T>> intentar<T>(
      ParteInicio parte,
      Future<List<T>> Function() f,
    ) async {
      try {
        return await f();
      } catch (e) {
        errores[parte] = mensajeDeError(e);
        return <T>[];
      }
    }

    final planilla = intentar(
      ParteInicio.planilla,
      () => const PlanillaDetalleService().detalle(desde: desde, hasta: hasta),
    );
    final bajas = intentar(
      ParteInicio.bajas,
      () => const BajasService().listar(desde: desde, hasta: hasta),
    );
    final faltas = intentar(
      ParteInicio.faltas,
      () => const FaltasService().faltasPeriodo(desde, hasta),
    );
    final ausencias = intentar(
      ParteInicio.ausencias,
      () => const AusenciasService().listar(),
    );
    final faltantes = intentar(
      ParteInicio.faltantes,
      () => const FaltasService().faltantes(hoy),
    );
    final faltistas = intentar(
      ParteInicio.faltistas,
      () => const DotacionService().faltistasDelDia(hoy),
    );
    final reportes = intentar(
      ParteInicio.reportes,
      () => const ReportesAusenciaService().listar(estado: 'pendiente'),
    );
    final alertas = intentar(
      ParteInicio.alertas,
      () => const ExpedientesService().alertas(),
    );
    final expedientes = intentar(
      ParteInicio.expedientes,
      () => const ExpedientesService().listar(),
    );
    return DatosInicio(
      hoy: hoy,
      desde: desde,
      hasta: hasta,
      planilla: await planilla,
      bajas: await bajas,
      faltas: await faltas,
      ausencias: await ausencias,
      faltantes: await faltantes,
      faltistas: await faltistas,
      reportesPendientes: await reportes,
      alertas: await alertas,
      expedientes: await expedientes,
      errores: errores,
    );
  }
}
