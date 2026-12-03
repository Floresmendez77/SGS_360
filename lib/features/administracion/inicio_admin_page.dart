// lib/features/administracion/inicio_admin_page.dart
// "Inicio" de Administración (Paso 17b): la primera pantalla al entrar.
// - Buscador global: nombre o carnet; al tocar un resultado se abre la
//   "Ficha del guardia".
// - Período arriba a la derecha: Hoy, Esta semana, Este mes, Quincena
//   actual o Rango (máximo 31 días). Todos los números cambian con él.
// - Tarjetas clicables; cada una abre un modal con tabla (buscar, filtrar,
//   ordenar, Exportar Excel y PDF de lo que se ve).
// - Resumen por región; al tocar una región se ven sus puestos.
// Los datos salen de las funciones existentes (ver inicio_admin_service).
import 'package:material_ui/material_ui.dart';

import '../../core/fecha_honduras.dart';
import '../../core/modal_tabla.dart';
import '../../core/responsivo.dart';
import '../../core/tabla.dart';
import '../../core/tema.dart';
import '../bajas/bajas_service.dart';
import '../dotacion/dotacion_service.dart';
import '../expedientes/expedientes_modelos.dart';
import '../faltas/faltas_service.dart';
import '../monitoreo/comunes.dart';
import '../reportes_ausencia/reportes_ausencia_service.dart';
import '../rrhh/planilla_service.dart' show formatoLempiras;
import 'ficha_guardia.dart';
import 'inicio_admin_datos.dart';
import 'inicio_admin_service.dart';
import 'planilla_admin_tab.dart';
import 'planilla_detalle_service.dart';

class InicioAdminPage extends StatefulWidget {
  /// Para pruebas: datos ya cargados (no consulta al servidor).
  final DatosInicio? datosIniciales;

  const InicioAdminPage({super.key, this.datosIniciales});

  @override
  State<InicioAdminPage> createState() => _InicioAdminPageState();
}

class _InicioAdminPageState extends State<InicioAdminPage>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const InicioAdminService();
  late final String _hoy = hoyHonduras();
  PeriodoInicio _periodo = PeriodoInicio.quincena;
  late String _desdeRango = '${_hoy.substring(0, 8)}01';
  late String _hastaRango = _hoy;

  DatosInicio? _datos;
  bool _cargando = false;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _datos = widget.datosIniciales;
    if (_datos == null) _cargar();
  }

  ({String desde, String hasta}) get _rango =>
      rangoDePeriodo(_periodo, _hoy, desde: _desdeRango, hasta: _hastaRango);

  Future<void> _cargar() async {
    final r = _rango;
    final error = validarRango31(r.desde, r.hasta);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _cargando = true;
      _error = null;
    });
    final d = await _servicio.cargar(desde: r.desde, hasta: r.hasta);
    if (!mounted) return;
    setState(() {
      _datos = d;
      _cargando = false;
    });
  }

  Future<void> _elegirRango() async {
    final h = DateTime.parse(_hoy);
    final r = await showDateRangePicker(
      context: context,
      firstDate: h.subtract(const Duration(days: 400)),
      lastDate: h,
      initialDateRange: DateTimeRange(
        start: DateTime.parse(_desdeRango),
        end: DateTime.parse(_hastaRango),
      ),
      helpText: 'Rango (máximo 31 días)',
    );
    if (r == null || !mounted) return;
    final desde = textoDeFecha(r.start), hasta = textoDeFecha(r.end);
    final error = validarRango31(desde, hasta);
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    setState(() {
      _periodo = PeriodoInicio.rango;
      _desdeRango = desde;
      _hastaRango = hasta;
    });
    await _cargar();
  }

  void _elegirPeriodo(PeriodoInicio p) {
    if (p == PeriodoInicio.rango) {
      _elegirRango();
      return;
    }
    setState(() => _periodo = p);
    _cargar();
  }

  String get _textoPeriodo {
    final d = _datos;
    final r = d == null ? _rango : (desde: d.desde, hasta: d.hasta);
    return r.desde == r.hasta
        ? fechaCorta(r.desde)
        : textoPeriodo(r.desde, r.hasta);
  }

  String get _sufijoArchivo {
    final d = _datos!;
    return '${d.desde}_a_${d.hasta}';
  }

  // ---------- Ficha ----------

  void _abrirFicha(
    String guardiaId, {
    String? nombre,
    String carnet = '',
    PestanaFicha pestana = PestanaFicha.resumen,
  }) {
    final d = _datos;
    if (d == null) return;
    final g =
        d.directorio[guardiaId] ??
        GuardiaInicio(
          guardiaId: guardiaId,
          nombre: nombre ?? '(nombre no disponible)',
          codigoCarnet: carnet,
        );
    abrirFichaGuardia(
      context,
      guardia: g,
      desde: d.desde,
      hasta: d.hasta,
      planilla: d.planilla.where((f) => f.guardiaId == guardiaId).firstOrNull,
      faltas: d.faltas.where((f) => f.guardiaId == guardiaId).firstOrNull,
      pestana: pestana,
    );
  }

  // ---------- Build ----------

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final tema = Theme.of(context);
    final d = _datos;
    final ancho = context.anchoPagina;
    final buscador = _BuscadorGlobal(
      directorio: d?.directorio,
      alElegir: (g) => _abrirFicha(g.guardiaId),
    );
    final periodo = _SelectorPeriodo(
      periodo: _periodo,
      textoRango: textoPeriodo(_desdeRango, _hastaRango),
      habilitado: !_cargando,
      alElegir: _elegirPeriodo,
    );
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          if (ancho >= limiteEscritorio)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: buscador,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                periodo,
              ],
            )
          else ...[
            buscador,
            const SizedBox(height: 12),
            periodo,
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Período: $_textoPeriodo',
                  style: tema.textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Actualizar',
                onPressed: _cargando ? null : _cargar,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          if (_cargando) const LinearProgressIndicator(),
          if (_error != null) CajaError(_error!, alReintentar: _cargar),
          const SizedBox(height: 8),
          if (d != null) ...[
            _tarjetas(context, d),
            const SizedBox(height: 24),
            Text('Resumen por región', style: tema.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Toca una región para ver sus puestos.',
              style: tema.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            if (d.error(ParteInicio.planilla) != null)
              CajaError(d.error(ParteInicio.planilla)!, alReintentar: _cargar)
            else
              _tablaRegiones(d),
          ] else if (!_cargando && _error == null)
            const Center(child: CircularProgressIndicator()),
        ],
      ),
    );
  }

  // ---------- Tarjetas ----------

  Widget _tarjetas(BuildContext context, DatosInicio d) {
    final t = d.totales;
    final docs = totalesDe(d.alertas);
    final automaticas = d.bajas.where((b) => b.automatica).length;
    final faltasN = d.ausenciasFaltas.where((f) => !f.justificada).length;
    final justificadasN = d.ausenciasFaltas.length - faltasN;
    final regiones = {for (final f in d.activos) f.regionNombre}.length;
    final puestos = d.puestosConFaltantes;
    return CuadriculaTarjetas(
      maxColumnas: 4,
      children: [
        TarjetaInicio(
          icono: Icons.payments_outlined,
          titulo: 'Neto a pagar',
          valor: formatoLempiras(t.neto),
          detalle:
              '${t.guardias} guardias · ${t.diasAPagar} días a pagar · '
              'bruto ${formatoLempiras(t.bruto)}',
          tono: TonoTarjeta.principal,
          error: d.error(ParteInicio.planilla),
          alTocar: () => _abrirPlanilla(d),
        ),
        TarjetaInicio(
          icono: Icons.person_remove_outlined,
          titulo: 'Bajas del período',
          valor: '${d.bajas.length}',
          detalle:
              '$automaticas automáticas · '
              '${d.bajas.length - automaticas} manuales',
          tono: d.bajas.isEmpty ? TonoTarjeta.normal : TonoTarjeta.aviso,
          error: d.error(ParteInicio.bajas),
          alTocar: () => _abrirBajas(d),
        ),
        TarjetaInicio(
          icono: Icons.event_busy_outlined,
          titulo: 'Ausencias y faltas',
          valor: '${d.ausenciasFaltas.length}',
          detalle:
              '$faltasN con faltas · $justificadasN ausencias justificadas',
          tono: faltasN > 0 ? TonoTarjeta.aviso : TonoTarjeta.normal,
          error: d.error(ParteInicio.faltas) ?? d.error(ParteInicio.ausencias),
          alTocar: () => _abrirAusenciasFaltas(d),
        ),
        TarjetaInicio(
          icono: Icons.group_off_outlined,
          titulo: 'Faltantes de hoy',
          valor: '${d.faltantesHoy}',
          detalle: puestos.isEmpty
              ? 'Ningún puesto con faltantes'
              : [
                  for (final p in puestos.take(3))
                    '${p.puestoNombre}: faltan ${p.faltan}',
                  if (puestos.length > 3) '+${puestos.length - 3} puestos más',
                ].join('\n'),
          tono: d.faltantesHoy > 0 ? TonoTarjeta.alerta : TonoTarjeta.ok,
          error: d.error(ParteInicio.faltantes),
          alTocar: () => _abrirFaltantes(d),
        ),
        TarjetaInicio(
          icono: Icons.groups_outlined,
          titulo: 'Guardias activos',
          valor: '${d.activos.length}',
          detalle: regiones == 1 ? 'en 1 región' : 'en $regiones regiones',
          error: d.error(ParteInicio.planilla),
          alTocar: () => _abrirActivos(d),
        ),
        TarjetaInicio(
          icono: Icons.money_off_outlined,
          titulo: 'Sin salario fijado',
          valor: '${d.sinSalarioFijado.length}',
          detalle: d.sinSalarioFijado.isEmpty
              ? 'Todos tienen salario'
              : 'RRHH debe fijar su salario',
          tono: d.sinSalarioFijado.isEmpty
              ? TonoTarjeta.ok
              : TonoTarjeta.alerta,
          error: d.error(ParteInicio.planilla),
          alTocar: () => _abrirSinSalario(d),
        ),
        TarjetaInicio(
          icono: Icons.medical_information_outlined,
          titulo: 'Reportes por verificar',
          valor: '${d.reportesPendientes.length}',
          detalle: 'Incapacidad o fallecimiento pendientes de RRHH',
          tono: d.reportesPendientes.isEmpty
              ? TonoTarjeta.normal
              : TonoTarjeta.aviso,
          error: d.error(ParteInicio.reportes),
          alTocar: () => _abrirReportes(d),
        ),
        TarjetaInicio(
          icono: Icons.folder_shared_outlined,
          titulo: 'Expedientes con pendientes',
          valor: '${d.guardiasConPendientes.length}',
          detalle:
              '${docs.vencidos} vencidos · ${docs.faltantes} faltantes · '
              '${docs.porVencer} por vencer',
          tono: docs.vencidos > 0 ? TonoTarjeta.alerta : TonoTarjeta.normal,
          error: d.error(ParteInicio.alertas),
          alTocar: () => _abrirDocumentos(d),
        ),
      ],
    );
  }

  // ---------- Resumen por región ----------

  Widget _tablaRegiones(DatosInicio d) {
    final total = ResumenRegionInicio(
      regionNombre: 'Total',
      activos: d.regiones.fold(0, (s, r) => s + r.activos),
      bajas: d.regiones.fold(0, (s, r) => s + r.bajas),
      faltas: d.regiones.fold(0, (s, r) => s + r.faltas),
      diasDescuento: d.regiones.fold(0, (s, r) => s + r.diasDescuento),
      neto: d.regiones.fold(0.0, (s, r) => s + r.neto),
    );
    return TablaDatos<ResumenRegionInicio>(
      filas: d.regiones,
      buscador: false,
      vacio: 'No hay guardias en este período.',
      alTocar: (r) => _abrirRegion(d, r),
      exportarComo: 'resumen_regiones_$_sufijoArchivo',
      tituloExportar: 'Resumen por región',
      subtituloExportar: 'Período: $_textoPeriodo',
      acciones: [
        Text(
          'Total: ${total.activos} activos · ${total.bajas} bajas · '
          '${total.faltas} faltas · ${total.diasDescuento} días desc. · '
          '${formatoLempiras(total.neto)}',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ],
      columnas: [
        ColumnaTabla(
          titulo: 'Región',
          texto: (r) => r.regionNombre,
          flex: 3,
          ancho: 160,
        ),
        ColumnaTabla(
          titulo: 'Guardias activos',
          texto: (r) => '${r.activos}',
          valor: (r) => r.activos,
          numerica: true,
        ),
        ColumnaTabla(
          titulo: 'Bajas',
          texto: (r) => '${r.bajas}',
          valor: (r) => r.bajas,
          numerica: true,
          ancho: 90,
        ),
        ColumnaTabla(
          titulo: 'Faltas',
          texto: (r) => '${r.faltas}',
          valor: (r) => r.faltas,
          numerica: true,
          ancho: 90,
        ),
        ColumnaTabla(
          titulo: 'Días de descuento',
          texto: (r) => '${r.diasDescuento}',
          valor: (r) => r.diasDescuento,
          numerica: true,
        ),
        ColumnaTabla(
          titulo: 'Neto',
          texto: (r) => formatoLempiras(r.neto),
          valor: (r) => r.neto,
          numerica: true,
          ancho: 140,
        ),
      ],
    );
  }

  // ---------- Modales ----------

  void _abrirPlanilla(DatosInicio d) => mostrarModalGrande<void>(
    context,
    titulo: 'Planilla',
    subtitulo: 'Todas las regiones · región › puesto › guardias',
    builder: (_) =>
        PlanillaAdminTab(desdeInicial: d.desde, hastaInicial: d.hasta),
  );

  List<ColumnaTabla<FilaPlanilla>> get _columnasGuardia => [
    ColumnaTabla(
      titulo: 'Guardia',
      texto: (f) => f.nombre,
      flex: 3,
      ancho: 200,
    ),
    ColumnaTabla(titulo: 'Carnet', texto: (f) => f.codigoCarnet, ancho: 100),
    ColumnaTabla(
      titulo: 'Región',
      texto: (f) => f.regionNombre,
      filtrable: true,
    ),
    ColumnaTabla(
      titulo: 'Puesto',
      texto: (f) => f.puestoNombre,
      filtrable: true,
      ancho: 160,
    ),
  ];

  void _abrirBajas(DatosInicio d) => mostrarModalTabla<Baja>(
    context,
    titulo: 'Bajas del período',
    subtitulo: _textoPeriodo,
    filas: d.bajas,
    exportarComo: 'bajas_$_sufijoArchivo',
    ordenInicial: 4,
    ascendenteInicial: false,
    alTocar: (b) =>
        _abrirFicha(b.guardiaId, nombre: b.nombre, carnet: b.codigoCarnet),
    arriba: [
      if (d.error(ParteInicio.bajas) != null)
        CajaError(d.error(ParteInicio.bajas)!),
    ],
    columnas: [
      ColumnaTabla(
        titulo: 'Guardia',
        texto: (b) => b.nombre,
        flex: 3,
        ancho: 200,
      ),
      ColumnaTabla(titulo: 'Carnet', texto: (b) => b.codigoCarnet, ancho: 100),
      ColumnaTabla(
        titulo: 'Puesto',
        texto: (b) => b.puestoNombre,
        filtrable: true,
        ancho: 160,
      ),
      ColumnaTabla(
        titulo: 'Región',
        texto: (b) => b.regionNombre,
        filtrable: true,
      ),
      ColumnaTabla(
        titulo: 'Fecha',
        texto: (b) => fechaCorta(b.fecha),
        valor: (b) => b.fecha,
        ancho: 110,
      ),
      ColumnaTabla(
        titulo: 'Tipo',
        texto: (b) => nombreTipoBaja(b.tipo),
        filtrable: true,
        ancho: 160,
      ),
      ColumnaTabla(
        titulo: 'Motivo',
        texto: (b) => b.motivoCorto,
        flex: 3,
        ancho: 220,
      ),
    ],
  );

  void _abrirAusenciasFaltas(DatosInicio d) =>
      mostrarModalTabla<FilaAusenciaFalta>(
        context,
        titulo: 'Ausencias y faltas',
        subtitulo: _textoPeriodo,
        filas: d.ausenciasFaltas,
        exportarComo: 'ausencias_y_faltas_$_sufijoArchivo',
        ordenInicial: 0,
        alTocar: (f) => _abrirFicha(
          f.guardiaId,
          nombre: f.nombre,
          carnet: f.codigoCarnet,
          pestana: PestanaFicha.asistencias,
        ),
        arriba: [
          for (final p in [ParteInicio.faltas, ParteInicio.ausencias])
            if (d.error(p) != null) CajaError(d.error(p)!),
        ],
        columnas: [
          ColumnaTabla(
            titulo: 'Guardia',
            texto: (f) => f.nombre,
            flex: 3,
            ancho: 200,
          ),
          ColumnaTabla(
            titulo: 'Carnet',
            texto: (f) => f.codigoCarnet,
            ancho: 100,
          ),
          ColumnaTabla(
            titulo: 'Puesto',
            texto: (f) => f.puestoNombre,
            filtrable: true,
            ancho: 160,
          ),
          ColumnaTabla(
            titulo: 'Región',
            texto: (f) => f.regionNombre,
            filtrable: true,
          ),
          ColumnaTabla(
            titulo: 'Tipo',
            texto: (f) => f.tipo,
            filtrable: true,
            ancho: 150,
            celda: (context, f) {
              final est = context.estados;
              return EtiquetaTabla(
                f.tipo,
                fondo: f.justificada ? est.okFondo : est.alertaFondo,
                color: f.justificada ? est.okTexto : est.alertaTexto,
              );
            },
          ),
          ColumnaTabla(
            titulo: 'Fechas',
            texto: (f) => f.fechas,
            valor: (f) => f.desde,
            ancho: 190,
          ),
          ColumnaTabla(
            titulo: 'Días',
            texto: (f) => numeroCorto(f.dias),
            valor: (f) => f.dias,
            numerica: true,
            ancho: 70,
            flex: 1,
          ),
          ColumnaTabla(
            titulo: 'Motivo / detalle',
            texto: (f) => f.motivo,
            flex: 4,
            ancho: 260,
          ),
        ],
      );

  void _abrirFaltantes(DatosInicio d) {
    final errorNombres = d.error(ParteInicio.faltistas);
    final porPuesto = d.puestosConFaltantes;
    if (errorNombres != null) {
      // Sin acceso a los nombres: se muestra la tabla por puesto.
      mostrarModalTabla<Faltante>(
        context,
        titulo: 'Faltantes de hoy',
        subtitulo: fechaCorta(d.hoy),
        filas: porPuesto,
        exportarComo: 'faltantes_${d.hoy}',
        vacio: 'Ningún puesto tiene faltantes hoy.',
        arriba: [CajaError(errorNombres)],
        columnas: [
          ColumnaTabla(
            titulo: 'Puesto',
            texto: (f) => f.puestoNombre,
            flex: 3,
            ancho: 200,
          ),
          ColumnaTabla(
            titulo: 'Región',
            texto: (f) => f.regionNombre ?? 'Sin región',
            filtrable: true,
          ),
          ColumnaTabla(
            titulo: 'Programados',
            texto: (f) => '${f.programados}',
            valor: (f) => f.programados,
            numerica: true,
          ),
          ColumnaTabla(
            titulo: 'Faltan',
            texto: (f) => '${f.faltan}',
            valor: (f) => f.faltan,
            numerica: true,
          ),
        ],
      );
      return;
    }
    mostrarModalTabla<Faltista>(
      context,
      titulo: 'Faltantes de hoy',
      subtitulo:
          '${fechaCorta(d.hoy)} · ${d.faltantesHoy} faltantes en '
          '${porPuesto.length} puestos',
      filas: d.faltistas,
      exportarComo: 'faltantes_${d.hoy}',
      ordenInicial: 2,
      vacio: 'Nadie falta hoy.',
      alTocar: (f) => _abrirFicha(
        f.guardiaId,
        nombre: f.nombreCompleto,
        carnet: f.codigoCarnet,
      ),
      arriba: [
        if (d.error(ParteInicio.faltantes) != null)
          CajaError(d.error(ParteInicio.faltantes)!),
      ],
      columnas: [
        ColumnaTabla(
          titulo: 'Guardia',
          texto: (f) => f.nombreCompleto,
          flex: 3,
          ancho: 200,
        ),
        ColumnaTabla(
          titulo: 'Carnet',
          texto: (f) => f.codigoCarnet,
          ancho: 100,
        ),
        ColumnaTabla(
          titulo: 'Puesto',
          texto: (f) => f.puestoNombre,
          filtrable: true,
          ancho: 160,
        ),
        ColumnaTabla(
          titulo: 'Región',
          texto: (f) => d.nombreRegion[f.regionId] ?? 'Sin región',
          filtrable: true,
        ),
        ColumnaTabla(titulo: 'Turno', texto: (f) => f.turno, ancho: 130),
        ColumnaTabla(
          titulo: 'Situación',
          texto: (f) => f.noAsistio ? 'No asistió' : 'Sin verificar',
          filtrable: true,
          ancho: 130,
        ),
        ColumnaTabla(
          titulo: 'Motivo',
          texto: (f) => f.motivo ?? '',
          flex: 3,
          ancho: 200,
        ),
      ],
    );
  }

  void _abrirActivos(DatosInicio d) => mostrarModalTabla<FilaPlanilla>(
    context,
    titulo: 'Guardias activos',
    subtitulo: '$_textoPeriodo · por región y puesto',
    filas: d.activos,
    exportarComo: 'guardias_activos_$_sufijoArchivo',
    ordenInicial: 2,
    alTocar: (f) => _abrirFicha(f.guardiaId),
    columnas: [
      ..._columnasGuardia,
      ColumnaTabla(
        titulo: 'Días programados',
        texto: (f) => '${f.diasProgramados}',
        valor: (f) => f.diasProgramados,
        numerica: true,
      ),
      ColumnaTabla(
        titulo: 'Salario diario',
        texto: (f) => f.salarioDiario == null
            ? 'Sin salario'
            : formatoLempiras(f.salarioDiario!),
        valor: (f) => f.salarioDiario ?? -1,
        numerica: true,
      ),
    ],
  );

  void _abrirSinSalario(DatosInicio d) => mostrarModalTabla<FilaPlanilla>(
    context,
    titulo: 'Guardias sin salario fijado',
    subtitulo: 'RRHH debe fijar el salario diario · $_textoPeriodo',
    filas: d.sinSalarioFijado,
    exportarComo: 'sin_salario_$_sufijoArchivo',
    ordenInicial: 0,
    vacio: 'Todos los guardias activos tienen salario.',
    alTocar: (f) => _abrirFicha(f.guardiaId, pestana: PestanaFicha.salario),
    columnas: [
      ..._columnasGuardia,
      ColumnaTabla(
        titulo: 'Días a pagar',
        texto: (f) => '${f.diasAPagar}',
        valor: (f) => f.diasAPagar,
        numerica: true,
      ),
    ],
  );

  void _abrirReportes(DatosInicio d) => mostrarModalTabla<ReporteAusencia>(
    context,
    titulo: 'Reportes por verificar',
    subtitulo: 'Incapacidad y fallecimiento pendientes de RRHH',
    filas: d.reportesPendientes,
    exportarComo: 'reportes_pendientes_${d.hoy}',
    ordenInicial: 4,
    vacio: 'No hay reportes pendientes.',
    alTocar: (r) =>
        _abrirFicha(r.guardiaId, nombre: r.nombre, carnet: r.codigoCarnet),
    arriba: [
      if (d.error(ParteInicio.reportes) != null)
        CajaError(d.error(ParteInicio.reportes)!),
    ],
    columnas: [
      ColumnaTabla(
        titulo: 'Guardia',
        texto: (r) => r.nombre,
        flex: 3,
        ancho: 200,
      ),
      ColumnaTabla(titulo: 'Carnet', texto: (r) => r.codigoCarnet, ancho: 100),
      ColumnaTabla(
        titulo: 'Puesto',
        texto: (r) => r.puestoNombre,
        filtrable: true,
        ancho: 160,
      ),
      ColumnaTabla(
        titulo: 'Tipo',
        texto: (r) => nombreTipoReporte(r.tipo),
        filtrable: true,
      ),
      ColumnaTabla(
        titulo: 'Fechas',
        texto: (r) => r.rango,
        valor: (r) => r.desde,
        ancho: 190,
      ),
      ColumnaTabla(
        titulo: 'Días',
        texto: (r) => '${r.dias}',
        valor: (r) => r.dias,
        numerica: true,
        ancho: 70,
        flex: 1,
      ),
      ColumnaTabla(
        titulo: 'Reportado por',
        texto: (r) => r.reportadoPorNombre,
        ancho: 160,
      ),
    ],
  );

  void _abrirDocumentos(DatosInicio d) => mostrarModalTabla<AlertaDocumento>(
    context,
    titulo: 'Expedientes con documentos pendientes',
    subtitulo:
        '${d.guardiasConPendientes.length} guardias · vencidos, faltantes '
        'o por vencer',
    filas: d.alertas,
    exportarComo: 'documentos_pendientes_${d.hoy}',
    vacio: 'Todos los expedientes están al día.',
    alTocar: (a) => _abrirFicha(
      a.guardiaId,
      nombre: a.guardiaNombre,
      carnet: a.codigoCarnet,
      pestana: PestanaFicha.documentos,
    ),
    arriba: [
      if (d.error(ParteInicio.alertas) != null)
        CajaError(d.error(ParteInicio.alertas)!),
    ],
    columnas: [
      ColumnaTabla(
        titulo: 'Guardia',
        texto: (a) => a.guardiaNombre,
        flex: 3,
        ancho: 200,
      ),
      ColumnaTabla(titulo: 'Carnet', texto: (a) => a.codigoCarnet, ancho: 100),
      ColumnaTabla(
        titulo: 'Región',
        texto: (a) => a.regionNombre,
        filtrable: true,
      ),
      ColumnaTabla(
        titulo: 'Puesto',
        texto: (a) => a.puestoNombre,
        filtrable: true,
        ancho: 160,
      ),
      ColumnaTabla(
        titulo: 'Documento',
        texto: (a) => a.tipoNombre,
        filtrable: true,
        ancho: 150,
      ),
      ColumnaTabla(
        titulo: 'Problema',
        texto: (a) => nombreEstado(a.problema),
        filtrable: true,
        ancho: 130,
      ),
      ColumnaTabla(titulo: 'Detalle', texto: textoAlerta, flex: 3, ancho: 240),
    ],
  );

  void _abrirRegion(DatosInicio d, ResumenRegionInicio r) {
    final filas = [
      for (final f in d.planilla)
        if ((f.regionId ?? 'n:${f.regionNombre}') ==
            (r.regionId ?? 'n:${r.regionNombre}'))
          f,
    ];
    final grupo = agruparPlanilla(filas).regiones.firstOrNull;
    final puestos = grupo?.puestos ?? const <GrupoPuesto>[];
    mostrarModalTabla<GrupoPuesto>(
      context,
      titulo: 'Región ${r.regionNombre}',
      subtitulo:
          '$_textoPeriodo · ${r.activos} activos · '
          '${formatoLempiras(r.neto)} neto · toca un puesto para ver sus '
          'guardias',
      filas: puestos,
      exportarComo:
          'region_${r.regionNombre.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}_$_sufijoArchivo',
      ordenInicial: 0,
      vacio: 'Esta región no tiene puestos con guardias en el período.',
      alTocar: (p) => _abrirPuesto(d, r, p),
      columnas: [
        ColumnaTabla(
          titulo: 'Puesto',
          texto: (p) => p.nombre,
          flex: 3,
          ancho: 200,
        ),
        ColumnaTabla(
          titulo: 'Guardias',
          texto: (p) => '${p.totales.guardias}',
          valor: (p) => p.totales.guardias,
          numerica: true,
          ancho: 90,
        ),
        ColumnaTabla(
          titulo: 'Bajas',
          texto: (p) => '${p.totales.bajas}',
          valor: (p) => p.totales.bajas,
          numerica: true,
          ancho: 80,
        ),
        ColumnaTabla(
          titulo: 'Días de descuento',
          texto: (p) => '${p.totales.diasDescuento}',
          valor: (p) => p.totales.diasDescuento,
          numerica: true,
        ),
        ColumnaTabla(
          titulo: 'Días a pagar',
          texto: (p) => '${p.totales.diasAPagar}',
          valor: (p) => p.totales.diasAPagar,
          numerica: true,
        ),
        ColumnaTabla(
          titulo: 'Sin salario',
          texto: (p) => '${p.totales.sinSalario}',
          valor: (p) => p.totales.sinSalario,
          numerica: true,
          ancho: 100,
        ),
        ColumnaTabla(
          titulo: 'Neto',
          texto: (p) => formatoLempiras(p.totales.neto),
          valor: (p) => p.totales.neto,
          numerica: true,
          ancho: 140,
        ),
      ],
    );
  }

  void _abrirPuesto(DatosInicio d, ResumenRegionInicio r, GrupoPuesto p) =>
      mostrarModalTabla<FilaPlanilla>(
        context,
        titulo: 'Puesto ${p.nombre}',
        subtitulo: '${r.regionNombre} · $_textoPeriodo',
        filas: p.filas,
        exportarComo: 'puesto_$_sufijoArchivo',
        ordenInicial: 0,
        alTocar: (f) => _abrirFicha(f.guardiaId),
        columnas: [
          ColumnaTabla(
            titulo: 'Guardia',
            texto: (f) => f.nombre,
            flex: 3,
            ancho: 200,
          ),
          ColumnaTabla(
            titulo: 'Carnet',
            texto: (f) => f.codigoCarnet,
            ancho: 100,
          ),
          ColumnaTabla(
            titulo: 'Estado',
            texto: (f) => f.deBaja ? 'Baja' : 'Activo',
            filtrable: true,
            ancho: 100,
          ),
          ColumnaTabla(
            titulo: 'Días a pagar',
            texto: (f) => '${f.diasAPagar}',
            valor: (f) => f.diasAPagar,
            numerica: true,
          ),
          ColumnaTabla(
            titulo: 'Neto',
            texto: (f) => formatoLempiras(f.neto),
            valor: (f) => f.neto,
            numerica: true,
            ancho: 130,
          ),
          ColumnaTabla(
            titulo: 'Observaciones',
            texto: (f) => f.observaciones,
            flex: 3,
            ancho: 220,
          ),
        ],
      );
}

// ---------- Piezas ----------

enum TonoTarjeta { normal, principal, ok, aviso, alerta }

/// Tarjeta grande y clicable del Inicio.
class TarjetaInicio extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final String valor;
  final String detalle;
  final TonoTarjeta tono;
  final String? error;
  final VoidCallback alTocar;

  const TarjetaInicio({
    super.key,
    required this.icono,
    required this.titulo,
    required this.valor,
    required this.detalle,
    this.tono = TonoTarjeta.normal,
    this.error,
    required this.alTocar,
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final est = context.estados;
    final esq = tema.colorScheme;
    final (Color? fondo, Color? letra) = switch (tono) {
      TonoTarjeta.normal => (null, null),
      TonoTarjeta.principal => (esq.primaryContainer, esq.onPrimaryContainer),
      TonoTarjeta.ok => (est.okFondo, est.okTexto),
      TonoTarjeta.aviso => (est.tardeFondo, est.tardeTexto),
      TonoTarjeta.alerta => (est.alertaFondo, est.alertaTexto),
    };
    return Card(
      margin: EdgeInsets.zero,
      color: fondo,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alTocar,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 150),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icono, color: letra),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        titulo,
                        style: tema.textTheme.titleSmall?.copyWith(
                          color: letra,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Icon(Icons.open_in_full, size: 16, color: letra),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  error == null ? valor : '—',
                  style: tema.textTheme.headlineMedium?.copyWith(
                    color: letra,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  error ?? detalle,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: error != null ? esq.error : letra,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).conCursorDeMano();
  }
}

/// Período: Hoy, Esta semana, Este mes, Quincena actual o Rango.
class _SelectorPeriodo extends StatelessWidget {
  final PeriodoInicio periodo;
  final String textoRango;
  final bool habilitado;
  final ValueChanged<PeriodoInicio> alElegir;

  const _SelectorPeriodo({
    required this.periodo,
    required this.textoRango,
    required this.habilitado,
    required this.alElegir,
  });

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    alignment: WrapAlignment.end,
    children: [
      for (final p in PeriodoInicio.values)
        ChoiceChip(
          label: Text(
            p == PeriodoInicio.rango && periodo == PeriodoInicio.rango
                ? textoRango
                : nombrePeriodo(p),
          ),
          avatar: p == PeriodoInicio.rango
              ? const Icon(Icons.date_range, size: 18)
              : null,
          selected: periodo == p,
          onSelected: habilitado ? (_) => alElegir(p) : null,
        ),
    ],
  );
}

/// Buscador global por nombre o carnet; los resultados salen mientras se
/// escribe. Enter abre el primero.
class _BuscadorGlobal extends StatefulWidget {
  final Map<String, GuardiaInicio>? directorio;
  final ValueChanged<GuardiaInicio> alElegir;

  const _BuscadorGlobal({required this.directorio, required this.alElegir});

  @override
  State<_BuscadorGlobal> createState() => _BuscadorGlobalState();
}

class _BuscadorGlobalState extends State<_BuscadorGlobal> {
  final _control = SearchController();

  @override
  void dispose() {
    _control.dispose();
    super.dispose();
  }

  Map<String, GuardiaInicio>? get directorio => widget.directorio;
  ValueChanged<GuardiaInicio> get alElegir => widget.alElegir;

  @override
  Widget build(BuildContext context) {
    return SearchAnchor(
      searchController: _control,
      viewHintText: 'Nombre o carnet del guardia',
      isFullScreen: context.esMovil,
      viewOnSubmitted: (texto) {
        final r = buscarGuardias(directorio?.values ?? const [], texto);
        if (r.isEmpty) return;
        _control.closeView(null);
        _control.clear();
        alElegir(r.first);
      },
      builder: (context, controller) => SearchBar(
        controller: controller,
        hintText: 'Buscar guardia por nombre o carnet',
        leading: const Icon(Icons.search),
        onTap: controller.openView,
        onChanged: (_) => controller.openView(),
      ),
      suggestionsBuilder: (context, controller) {
        final mapa = directorio;
        if (mapa == null) {
          return const [ListTile(title: Text('Cargando guardias…'))];
        }
        final texto = controller.text.trim();
        if (texto.isEmpty) {
          return const [
            ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('Escribe el nombre o el carnet.'),
            ),
          ];
        }
        final r = buscarGuardias(mapa.values, texto);
        if (r.isEmpty) {
          return const [ListTile(title: Text('Ningún guardia coincide.'))];
        }
        return [
          for (final g in r)
            ListTile(
              leading: Icon(g.deBaja ? Icons.person_off : Icons.person),
              title: Text(g.nombre),
              subtitle: Text(
                [
                  if (g.codigoCarnet.isNotEmpty) g.codigoCarnet,
                  g.puestoNombre,
                  g.regionNombre,
                  if (g.deBaja) 'De baja',
                ].join(' · '),
              ),
              onTap: () {
                controller.closeView(null);
                controller.clear();
                alElegir(g);
              },
            ),
        ];
      },
    );
  }
}
