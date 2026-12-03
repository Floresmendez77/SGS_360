// lib/features/rrhh/panel_rrhh_page.dart
// Panel de RRHH: pestañas Tardanzas, Faltistas, Asistencias, Salarios,
// Planilla, Guardias y Supervisores. En la barra: Reportes por verificar
// (con contador de pendientes), Faltas del período y el menú con Ausencias
// (registrar y anular), Bajas (reactivar y revisar) y Tipos de documento.
// Pestaña Expedientes (Paso 16): documentos pendientes y expedientes.
import 'package:material_ui/material_ui.dart';

import '../ausencias/ausencias_page.dart';
import '../auth/auth_service.dart';
import '../auth/boton_salir.dart';
import '../auth/titulo_panel.dart';
import '../bajas/bajas_page.dart';
import '../dotacion/faltistas_tab.dart';
import '../expedientes/expedientes_tab.dart';
import '../expedientes/tipos_documento_page.dart';
import '../faltas/faltas_periodo_page.dart';
import '../guardias/guardias_tab.dart';
import '../reportes_ausencia/reportes_ausencia_page.dart';
import '../reportes_ausencia/reportes_ausencia_service.dart';
import '../supervisores/puntualidad_tab.dart';
import 'asistencias_tab.dart';
import 'planilla_tab.dart';
import 'salarios_tab.dart';
import 'tardanzas_tab.dart';

class PanelRrhhPage extends StatefulWidget {
  final Perfil perfil;

  const PanelRrhhPage({super.key, required this.perfil});

  @override
  State<PanelRrhhPage> createState() => _PanelRrhhPageState();
}

class _PanelRrhhPageState extends State<PanelRrhhPage> {
  final _pendientes = ValueNotifier<int>(0);
  final _reportesPendientes = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    _contarReportes();
  }

  Future<void> _contarReportes() async {
    try {
      final n = await const ReportesAusenciaService().pendientes();
      if (mounted) _reportesPendientes.value = n;
    } catch (_) {
      // Sin contador si no se puede leer; la pantalla muestra el error.
    }
  }

  Future<void> _abrirReportes() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ReportesAusenciaPage(
          titulo: 'Reportes por verificar',
          puedeVerificar: true,
          estadoInicial: 'pendiente',
          alContarPendientes: (n) => _reportesPendientes.value = n,
        ),
      ),
    );
    if (mounted) await _contarReportes();
  }

  @override
  void dispose() {
    _pendientes.dispose();
    _reportesPendientes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 8,
      child: Scaffold(
        appBar: AppBar(
          title: TituloPanel(seccion: 'RRHH', perfil: widget.perfil),
          actions: [
            ValueListenableBuilder<int>(
              valueListenable: _reportesPendientes,
              builder: (context, n, _) => IconButton(
                tooltip: 'Reportes por verificar',
                onPressed: _abrirReportes,
                icon: Badge(
                  isLabelVisible: n > 0,
                  label: Text('$n'),
                  child: const Icon(Icons.medical_information_outlined),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Faltas del período',
              icon: const Icon(Icons.event_busy),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => const FaltasPeriodoPage()),
              ),
            ),
            PopupMenuButton<Widget>(
              tooltip: 'Más opciones',
              onSelected: (pagina) =>
                  Navigator.of(context)
                      .push<void>(MaterialPageRoute(builder: (_) => pagina)),
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: AusenciasPage(puedeEditar: true),
                  child: ListTile(
                    leading: Icon(Icons.event_available),
                    title: Text('Ausencias'),
                  ),
                ),
                PopupMenuItem(
                  value: BajasPage(rol: widget.perfil.rol),
                  child: const ListTile(
                    leading: Icon(Icons.person_remove),
                    title: Text('Bajas'),
                  ),
                ),
                const PopupMenuItem(
                  value: TiposDocumentoPage(),
                  child: ListTile(
                    leading: Icon(Icons.folder_copy_outlined),
                    title: Text('Tipos de documento'),
                  ),
                ),
              ],
            ),
            const BotonSalir(),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(
                child: ValueListenableBuilder<int>(
                  valueListenable: _pendientes,
                  builder: (context, n, _) => Badge(
                    isLabelVisible: n > 0,
                    label: Text('$n'),
                    offset: const Offset(14, -6),
                    child: const Text('Tardanzas'),
                  ),
                ),
              ),
              const Tab(text: 'Faltistas'),
              const Tab(text: 'Asistencias'),
              const Tab(text: 'Salarios'),
              const Tab(text: 'Planilla'),
              const Tab(text: 'Guardias'),
              const Tab(text: 'Supervisores'),
              const Tab(text: 'Expedientes'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            TardanzasTab(pendientes: _pendientes),
            const FaltistasTab(),
            const AsistenciasTab(),
            const SalariosTab(),
            const PlanillaTab(),
            GuardiasTab(rol: widget.perfil.rol),
            const PuntualidadTab(),
            const ExpedientesTab(),
          ],
        ),
      ),
    );
  }
}
