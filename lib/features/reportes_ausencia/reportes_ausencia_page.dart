// lib/features/reportes_ausencia/reportes_ausencia_page.dart
// Lista de reportes de incapacidad y fallecimiento:
// - "Mis reportes" (supervisor y jefe_regional: el servidor solo devuelve
//   los suyos), con "Nuevo reporte".
// - "Reportes por verificar" (rrhh): abre el detalle con Aprobar/Rechazar.
// - Lectura (administracion, gerencia, monitoreo, jefe_operaciones).
// Filtro por estado. Pendientes primero. En pantalla grande, tabla con
// orden, búsqueda y filtros (Paso 17).
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/responsivo.dart';
import '../../core/tabla.dart';
import '../monitoreo/comunes.dart';
import 'reportar_ausencia_page.dart';
import 'reporte_ausencia_detalle_page.dart';
import 'reportes_ausencia_service.dart';
import 'reportes_ausencia_widgets.dart';

class ReportesAusenciaPage extends StatefulWidget {
  final String titulo;

  /// Muestra "Nuevo reporte".
  final bool puedeReportar;

  /// rrhh: Aprobar / Rechazar en el detalle.
  final bool puedeVerificar;

  /// Estado inicial del filtro (null = todos).
  final String? estadoInicial;

  /// Sin AppBar (para ponerla dentro de una pestaña).
  final bool embebida;

  /// Se llama con la cantidad de pendientes cada vez que carga.
  final ValueChanged<int>? alContarPendientes;

  const ReportesAusenciaPage({
    super.key,
    this.titulo = 'Reportes de ausencia',
    this.puedeReportar = false,
    this.puedeVerificar = false,
    this.estadoInicial,
    this.embebida = false,
    this.alContarPendientes,
  });

  @override
  State<ReportesAusenciaPage> createState() => _ReportesAusenciaPageState();
}

class _ReportesAusenciaPageState extends State<ReportesAusenciaPage> {
  final _servicio = const ReportesAusenciaService();
  List<ReporteAusencia> _lista = [];
  late String? _estado = widget.estadoInicial;
  bool _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final l = await _servicio.listar();
      if (!mounted) return;
      setState(() => _lista = l);
      widget.alContarPendientes?.call(l.where((r) => r.pendiente).length);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _nuevo() async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const ReportarAusenciaPage()),
    );
    if (ok != true || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Reporte enviado. RRHH lo verificará.')),
    );
    await _cargar();
  }

  Future<void> _abrir(ReporteAusencia r) async {
    final cambio = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ReporteAusenciaDetallePage(
          reporte: r,
          puedeVerificar: widget.puedeVerificar,
        ),
      ),
    );
    if (cambio == true && mounted) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final visibles = _estado == null
        ? _lista
        : _lista.where((r) => r.estado == _estado).toList();
    final filtros = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final e in [null, 'pendiente', 'verificado', 'rechazado'])
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(
                  e == null
                      ? 'Todos (${_lista.length})'
                      : '${chipEstadoReporte(e).texto} '
                            '(${_lista.where((r) => r.estado == e).length})',
                ),
                selected: _estado == e,
                onSelected: (_) => setState(() => _estado = e),
              ),
            ),
        ],
      ),
    );
    final cuerpo = context.usaTablas
        ? VistaTabla(
            arriba: [
              filtros,
              const SizedBox(height: 8),
              if (_cargando) const LinearProgressIndicator(),
              if (_error != null) CajaError(_error!, alReintentar: _cargar),
            ],
            tabla: TablaDatos<ReporteAusencia>(
              filas: visibles,
              textoBuscar: 'Buscar guardia, puesto o carnet',
              vacio: 'No hay reportes en los últimos 60 días.',
              alTocar: _abrir,
              acciones: [
                IconButton(
                  tooltip: 'Actualizar',
                  onPressed: _cargar,
                  icon: const Icon(Icons.refresh),
                ),
              ],
              columnas: [
                ColumnaTabla(
                  titulo: 'Guardia',
                  ancho: 200,
                  flex: 4,
                  texto: (r) => r.nombre,
                ),
                ColumnaTabla(titulo: 'Carnet', texto: (r) => r.codigoCarnet),
                ColumnaTabla(
                  titulo: 'Puesto',
                  ancho: 160,
                  flex: 3,
                  filtrable: true,
                  texto: (r) => r.puestoNombre,
                ),
                ColumnaTabla(
                  titulo: 'Tipo',
                  ancho: 150,
                  filtrable: true,
                  texto: (r) => nombreTipoReporte(r.tipo),
                  celda: (_, r) => ChipTipoReporte(r.tipo),
                ),
                ColumnaTabla(
                  titulo: 'Desde',
                  texto: (r) => fechaCorta(r.desde),
                  valor: (r) => r.desde,
                ),
                ColumnaTabla(
                  titulo: 'Hasta',
                  texto: (r) => fechaCorta(r.hasta),
                  valor: (r) => r.hasta,
                ),
                ColumnaTabla(
                  titulo: 'Reportado por',
                  ancho: 160,
                  flex: 3,
                  texto: (r) => r.reportadoPorNombre,
                ),
                ColumnaTabla(
                  titulo: 'Estado',
                  ancho: 130,
                  texto: (r) => chipEstadoReporte(r.estado).texto,
                  celda: (_, r) => ChipEstadoReporte(r.estado),
                ),
              ],
            ),
          )
        : RefreshIndicator(
            onRefresh: _cargar,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
              children: [
                filtros,
                if (_cargando) const LinearProgressIndicator(),
                if (_error != null) CajaError(_error!, alReintentar: _cargar),
                if (!_cargando && _error == null && visibles.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No hay reportes en los últimos 60 días.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                for (final r in visibles)
                  FilaReporteAusencia(r, alTocar: () => _abrir(r)),
              ],
            ),
          );
    final boton = widget.puedeReportar
        ? FloatingActionButton.extended(
            heroTag: 'nuevo-reporte-ausencia',
            onPressed: _nuevo,
            icon: const Icon(Icons.add),
            label: const Text('Nuevo reporte'),
          )
        : null;
    return Scaffold(
      appBar: widget.embebida ? null : AppBar(title: Text(widget.titulo)),
      floatingActionButton: boton,
      body: cuerpo,
    );
  }
}

/// Ícono "Mis reportes" (supervisor y jefe_regional): abre la lista de sus
/// reportes de incapacidad o fallecimiento, con "Nuevo reporte".
class BotonMisReportesAusencia extends StatelessWidget {
  const BotonMisReportesAusencia({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Mis reportes de incapacidad o fallecimiento',
    icon: const Icon(Icons.medical_information_outlined),
    onPressed: () => Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => const ReportesAusenciaPage(
          titulo: 'Mis reportes',
          puedeReportar: true,
        ),
      ),
    ),
  );
}
