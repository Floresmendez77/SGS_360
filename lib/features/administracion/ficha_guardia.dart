// lib/features/administracion/ficha_guardia.dart
// Modal "Ficha del guardia" (Paso 17b), solo lectura para Administración.
// Cabecera: nombre, carnet, puesto, región y estado (activo o baja con fecha
// y motivo). Pestañas: Resumen del período, Asistencias (tabla por día),
// Salario y descuentos, Expediente (datos que llena RRHH; cuentas y DNI
// enmascarados hasta tocar "Mostrar") y Documentos (estado y ver archivo).
// Los datos personales NO se escriben aquí: los llena RRHH.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/modal_tabla.dart';
import '../../core/responsivo.dart';
import '../../core/tabla.dart';
import '../../core/tema.dart';
import '../expedientes/expedientes_modelos.dart';
import '../expedientes/expedientes_service.dart';
import '../expedientes/expedientes_widgets.dart' show ChipEstado;
import '../faltas/faltas_service.dart';
import '../monitoreo/comunes.dart';
import '../rrhh/planilla_service.dart' show formatoLempiras;
import '../rrhh/rrhh_service.dart';
import 'inicio_admin_datos.dart';
import 'planilla_detalle_service.dart';

/// Pestañas de la ficha.
enum PestanaFicha { resumen, asistencias, salario, expediente, documentos }

const avisoExpedienteVacio = 'RRHH aún no llena el expediente de este guardia';

Future<void> abrirFichaGuardia(
  BuildContext context, {
  required GuardiaInicio guardia,
  required String desde,
  required String hasta,
  FilaPlanilla? planilla,
  FaltaPeriodo? faltas,
  PestanaFicha pestana = PestanaFicha.resumen,
}) => mostrarModalGrande<void>(
  context,
  titulo: guardia.nombre,
  subtitulo: 'Ficha del guardia · ${textoPeriodo(desde, hasta)}',
  builder: (_) => FichaGuardia(
    guardia: guardia,
    desde: desde,
    hasta: hasta,
    planilla: planilla,
    faltas: faltas,
    pestana: pestana,
  ),
);

class FichaGuardia extends StatefulWidget {
  final GuardiaInicio guardia;
  final String desde;
  final String hasta;
  final FilaPlanilla? planilla;
  final FaltaPeriodo? faltas;
  final PestanaFicha pestana;

  /// Para pruebas: no consulta al servidor.
  final bool cargar;

  const FichaGuardia({
    super.key,
    required this.guardia,
    required this.desde,
    required this.hasta,
    this.planilla,
    this.faltas,
    this.pestana = PestanaFicha.resumen,
    this.cargar = true,
  });

  @override
  State<FichaGuardia> createState() => _FichaGuardiaState();
}

class _FichaGuardiaState extends State<FichaGuardia> {
  Expediente? _expediente;
  String? _errorExpediente;
  bool _cargandoExpediente = true;

  List<AsistenciaRrhh>? _asistencias;
  List<String> _avisos = const [];
  String? _errorAsistencias;

  bool _mostrarSensibles = false;

  @override
  void initState() {
    super.initState();
    if (widget.cargar) {
      _cargarExpediente();
      _cargarAsistencias();
    } else {
      _cargandoExpediente = false;
      _asistencias = const [];
    }
  }

  Future<void> _cargarExpediente() async {
    setState(() {
      _cargandoExpediente = true;
      _errorExpediente = null;
    });
    try {
      final e = await const ExpedientesService().obtener(
        widget.guardia.guardiaId,
      );
      if (mounted) setState(() => _expediente = e);
    } catch (e) {
      if (mounted) setState(() => _errorExpediente = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargandoExpediente = false);
    }
  }

  Future<void> _cargarAsistencias() async {
    setState(() => _errorAsistencias = null);
    try {
      final r = await const RrhhService().asistenciasDeGuardia(
        guardiaId: widget.guardia.guardiaId,
        desde: widget.desde,
        hasta: widget.hasta,
      );
      if (mounted) {
        setState(() {
          _asistencias = r.datos;
          _avisos = r.avisos;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _errorAsistencias = mensajeDeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: PestanaFicha.values.length,
      initialIndex: widget.pestana.index,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cabecera(context),
          const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(icon: Icon(Icons.insights_outlined), text: 'Resumen'),
              Tab(icon: Icon(Icons.event_note), text: 'Asistencias'),
              Tab(icon: Icon(Icons.payments_outlined), text: 'Salario'),
              Tab(icon: Icon(Icons.badge_outlined), text: 'Expediente'),
              Tab(icon: Icon(Icons.folder_outlined), text: 'Documentos'),
            ],
          ),
          const Divider(height: 1),
          Expanded(
            child: TabBarView(
              children: [
                _resumen(context),
                _tablaAsistencias(context),
                _salario(context),
                _datosExpediente(context),
                _documentos(context),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Cabecera ----------

  Widget _cabecera(BuildContext context) {
    final g = widget.guardia;
    final est = context.estados;
    Widget dato(IconData icono, String texto) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [Icon(icono, size: 18), const SizedBox(width: 6), Text(texto)],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Wrap(
        spacing: 20,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          dato(
            Icons.badge_outlined,
            g.codigoCarnet.isEmpty ? 'Sin carnet' : g.codigoCarnet,
          ),
          dato(Icons.location_on_outlined, g.puestoNombre),
          dato(Icons.map_outlined, g.regionNombre),
          EtiquetaTabla(
            g.estadoTexto,
            fondo: g.deBaja ? est.alertaFondo : est.okFondo,
            color: g.deBaja ? est.alertaTexto : est.okTexto,
            icono: g.deBaja ? Icons.person_off : Icons.check_circle,
          ),
        ],
      ),
    );
  }

  // ---------- Resumen ----------

  Widget _resumen(BuildContext context) {
    final p = widget.planilla;
    final f = widget.faltas;
    final a = _asistencias;
    final asistidos = a
        ?.where((x) => x.estado == 'asistio' || x.estado == 'tardo')
        .length;
    final faltasN = a != null
        ? a.where((x) => x.estado == 'no_asistio').length
        : f?.ausencias;
    final tardanzas = a != null
        ? a.where((x) => x.estado == 'tardo').length
        : f?.tardanzasNoCompensadas;
    String n(int? v) => v == null ? '—' : '$v';
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (p == null)
          const _Aviso(
            'Este guardia no tiene turnos en la planilla de este período.',
          ),
        if (_errorAsistencias != null)
          CajaError(_errorAsistencias!, alReintentar: _cargarAsistencias),
        CuadriculaTarjetas(
          maxColumnas: 4,
          children: [
            _Dato('Días programados', n(p?.diasProgramados)),
            _Dato('Días asistidos', n(asistidos)),
            _Dato('Faltas', n(faltasN)),
            _Dato('Tardanzas', n(tardanzas)),
            _Dato('Días justificados', n(p?.diasJustificados)),
            _Dato('Días de descuento', n(p?.diasDescuento)),
            _Dato('Días a pagar', n(p?.diasAPagar), fuerte: true),
            _Dato(
              'A pagar en el período',
              p == null ? '—' : formatoLempiras(p.neto),
              fuerte: true,
            ),
          ],
        ),
        if (a == null && _errorAsistencias == null)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: LinearProgressIndicator(),
          ),
      ],
    );
  }

  // ---------- Asistencias ----------

  Widget _tablaAsistencias(BuildContext context) {
    if (_errorAsistencias != null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          CajaError(_errorAsistencias!, alReintentar: _cargarAsistencias),
        ],
      );
    }
    final a = _asistencias;
    if (a == null) return const Center(child: CircularProgressIndicator());
    final est = context.estados;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final aviso in _avisos) _Aviso(aviso),
          Expanded(
            child: TablaDatos<AsistenciaRrhh>(
              filas: a,
              ordenInicial: 0,
              ascendenteInicial: false,
              vacio: 'Sin asistencias registradas en este período.',
              exportarComo:
                  'asistencias_${widget.guardia.codigoCarnet}_${widget.desde}_${widget.hasta}',
              tituloExportar: 'Asistencias de ${widget.guardia.nombre}',
              subtituloExportar:
                  'Período: ${textoPeriodo(widget.desde, widget.hasta)}',
              columnas: [
                ColumnaTabla(
                  titulo: 'Fecha',
                  texto: (x) => fechaCorta(x.fecha),
                  valor: (x) => x.fecha,
                  ancho: 110,
                ),
                ColumnaTabla(
                  titulo: 'Estado',
                  texto: (x) => x.estadoTexto,
                  filtrable: true,
                  ancho: 150,
                  celda: (_, x) {
                    final (fondo, color) = switch (x.estado) {
                      'asistio' => (est.okFondo, est.okTexto),
                      'tardo' => (est.tardeFondo, est.tardeTexto),
                      _ => (est.alertaFondo, est.alertaTexto),
                    };
                    return EtiquetaTabla(
                      x.estadoTexto,
                      fondo: fondo,
                      color: color,
                    );
                  },
                ),
                ColumnaTabla(
                  titulo: 'Llegada',
                  texto: (x) => x.horaLlegada ?? '—',
                  ancho: 90,
                  flex: 1,
                ),
                ColumnaTabla(
                  titulo: 'Min. tarde',
                  texto: (x) => x.minutosTarde > 0 ? '${x.minutosTarde}' : '',
                  valor: (x) => x.minutosTarde,
                  numerica: true,
                  ancho: 90,
                  flex: 1,
                ),
                ColumnaTabla(
                  titulo: 'Salida antic.',
                  texto: (x) => x.salidaAnticipada ? 'Sí' : 'No',
                  ancho: 100,
                  flex: 1,
                ),
                ColumnaTabla(
                  titulo: 'Puesto',
                  texto: (x) => x.puesto,
                  ancho: 160,
                ),
                ColumnaTabla(
                  titulo: 'Observaciones',
                  texto: (x) => x.motivoAusencia ?? '',
                  ancho: 200,
                  flex: 3,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Salario y descuentos ----------

  Widget _salario(BuildContext context) {
    final p = widget.planilla;
    final f = widget.faltas;
    final est = context.estados;
    if (p == null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          _Aviso(
            'Este guardia no tiene turnos en la planilla de este período.',
          ),
        ],
      );
    }
    final sinSalario = p.sinSalario || p.salarioDiario == null;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (sinSalario)
          Card(
            color: est.alertaFondo,
            child: ListTile(
              leading: Icon(Icons.warning_amber, color: est.alertaTexto),
              title: Text(
                'Sin salario fijado',
                style: TextStyle(
                  color: est.alertaTexto,
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: Text(
                'RRHH debe fijar el salario diario para calcular el pago.',
                style: TextStyle(color: est.alertaTexto),
              ),
            ),
          ),
        AnchoFormulario(
          child: Card(
            child: Column(
              children: [
                _Linea(
                  'Salario diario',
                  sinSalario
                      ? 'Sin salario'
                      : formatoLempiras(p.salarioDiario!),
                ),
                _Linea('Días programados', '${p.diasProgramados}'),
                _Linea('Días justificados', '${p.diasJustificados}'),
                _Linea('Días de descuento', '${p.diasDescuento}'),
                _Linea('Días a pagar', '${p.diasAPagar}'),
                const Divider(height: 1),
                _Linea('Bruto', formatoLempiras(p.bruto)),
                _Linea('Descuento', '− ${formatoLempiras(p.descuento)}'),
                _Linea('Neto a pagar', formatoLempiras(p.neto), fuerte: true),
              ],
            ),
          ),
        ),
        if (f != null) ...[
          const SizedBox(height: 12),
          AnchoFormulario(
            child: Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const ListTile(
                    leading: Icon(Icons.event_busy),
                    title: Text('Detalle de los descuentos'),
                  ),
                  _Linea('Faltas', '${f.ausencias}'),
                  _Linea('Salidas anticipadas', '${f.salidasAnticipadas}'),
                  _Linea(
                    'Tardanzas no compensadas',
                    '${f.tardanzasNoCompensadas}',
                  ),
                  _Linea('Días de descuento', f.textoDescuento, fuerte: true),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  // ---------- Expediente ----------

  Widget _datosExpediente(BuildContext context) {
    if (_cargandoExpediente) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_errorExpediente != null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          CajaError(_errorExpediente!, alReintentar: _cargarExpediente),
        ],
      );
    }
    final d = _expediente?.datos;
    if (d == null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: const [_Aviso(avisoExpedienteVacio, icono: Icons.info)],
      );
    }
    final ocultar = !_mostrarSensibles;
    final banco = bancoDe(d.cuentaBac, d.cuentaFicohsa);
    String o(String? v) => (v ?? '').trim().isEmpty ? 'Sin dato' : v!.trim();
    String f(String? v) => v == null ? 'Sin dato' : fechaCorta(v);
    String s(String? v) {
      if ((v ?? '').trim().isEmpty) return 'Sin dato';
      return ocultar ? enmascarar(v) : v!;
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AnchoFormulario(
          child: Card(
            child: Column(
              children: [
                const ListTile(
                  leading: Icon(Icons.person_outline),
                  title: Text('Datos generales'),
                  subtitle: Text('Los llena RRHH · solo lectura'),
                ),
                _Linea('Género', nombreGenero(d.genero)),
                _Linea('Nacimiento', f(d.fechaNacimiento)),
                _Linea('Ingreso', f(d.fechaIngreso)),
                _Linea('Tipo de puesto', o(d.tipoPuesto)),
                _Linea('Proyecto', o(d.proyecto)),
                _Linea('Plaza / jefe', o(d.plazaJefe)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        AnchoFormulario(
          child: Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.account_balance),
                  title: const Text('Banco y reemplazo'),
                  trailing: TextButton.icon(
                    onPressed: () =>
                        setState(() => _mostrarSensibles = !_mostrarSensibles),
                    icon: Icon(
                      ocultar ? Icons.visibility : Icons.visibility_off,
                    ),
                    label: Text(ocultar ? 'Mostrar' : 'Ocultar'),
                  ),
                ),
                _Linea('Banco', nombreBanco(banco)),
                if (pideCuentaBac(banco)) _Linea('Cuenta BAC', s(d.cuentaBac)),
                if (pideCuentaFicohsa(banco))
                  _Linea('Cuenta Ficohsa', s(d.cuentaFicohsa)),
                _Linea('Reemplazo de', o(d.reemplazoNombre)),
                _Linea('DNI del reemplazado', s(d.reemplazoDni)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ---------- Documentos ----------

  Widget _documentos(BuildContext context) {
    if (_cargandoExpediente) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_errorExpediente != null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          CajaError(_errorExpediente!, alReintentar: _cargarExpediente),
        ],
      );
    }
    final docs = _expediente?.documentos ?? const <DocumentoExpediente>[];
    if (docs.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: const [_Aviso('No hay documentos registrados.')],
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_expediente?.datos == null)
          const _Aviso(avisoExpedienteVacio, icono: Icons.info),
        for (final d in docs)
          Card(
            child: ListTile(
              leading: Icon(
                d.tieneArchivo ? Icons.description : Icons.description_outlined,
              ),
              title: Text(d.nombre),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ChipEstado(d.estado),
                    Text(detalleEstado(d)),
                    if (d.fechaEmision != null)
                      Text('Emitido ${fechaCorta(d.fechaEmision!)}'),
                  ],
                ),
              ),
              trailing: d.tieneArchivo
                  ? OutlinedButton.icon(
                      onPressed: () => _verArchivo(d.archivoRuta!),
                      icon: const Icon(Icons.open_in_new),
                      label: const Text('Ver archivo'),
                    )
                  : const Text('Sin archivo'),
            ),
          ),
      ],
    );
  }

  Future<void> _verArchivo(String ruta) async {
    final mensajero = ScaffoldMessenger.maybeOf(context);
    try {
      await const ExpedientesService().abrirArchivo(ruta);
    } catch (e) {
      mensajero?.showSnackBar(SnackBar(content: Text(mensajeDeError(e))));
    }
  }
}

// ---------- Piezas ----------

class _Dato extends StatelessWidget {
  final String etiqueta;
  final String valor;
  final bool fuerte;

  const _Dato(this.etiqueta, this.valor, {this.fuerte = false});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Card(
      color: fuerte ? tema.colorScheme.primaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(etiqueta, style: tema.textTheme.labelLarge),
            const SizedBox(height: 4),
            Text(
              valor,
              style: tema.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: fuerte ? tema.colorScheme.onPrimaryContainer : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Linea extends StatelessWidget {
  final String etiqueta;
  final String valor;
  final bool fuerte;

  const _Linea(this.etiqueta, this.valor, {this.fuerte = false});

  @override
  Widget build(BuildContext context) {
    final estilo = fuerte
        ? const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Expanded(child: Text(etiqueta, style: estilo)),
          Flexible(
            child: Text(valor, textAlign: TextAlign.right, style: estilo),
          ),
        ],
      ),
    );
  }
}

class _Aviso extends StatelessWidget {
  final String texto;
  final IconData icono;

  const _Aviso(this.texto, {this.icono = Icons.info_outline});

  @override
  Widget build(BuildContext context) {
    final est = context.estados;
    return Card(
      color: est.tardeFondo,
      child: ListTile(
        leading: Icon(icono, color: est.tardeTexto),
        title: Text(
          texto,
          style: TextStyle(color: est.tardeTexto, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
