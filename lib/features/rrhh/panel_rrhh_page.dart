// lib/features/rrhh/panel_rrhh_page.dart
// Panel de RRHH: pestañas Tardanzas, Faltistas, Asistencias, Salarios,
// Planilla, Guardias y Supervisores. En la barra: Reportes por verificar
// (con contador de pendientes), Faltas del período y el menú con Ausencias
// (registrar y anular), Bajas (reactivar y revisar) y Tipos de documento.
// Pestaña Expedientes (Paso 16): documentos pendientes y expedientes.
// En escritorio (más de 1100 px) todo va en el menú lateral (Paso 17).
import 'package:material_ui/material_ui.dart';

import '../../core/responsivo.dart';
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
import '../panel/panel_escritorio.dart';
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

  Widget _escritorio() => PanelEscritorio(
    perfil: widget.perfil,
    seccion: 'RRHH',
    secciones: [
      SeccionPanel(
        grupo: 'Asistencia',
        titulo: 'Tardanzas',
        icono: Icons.timer_outlined,
        insignia: _pendientes,
        constructor: (_) => TardanzasTab(pendientes: _pendientes),
      ),
      SeccionPanel(
        titulo: 'Faltistas',
        icono: Icons.person_off_outlined,
        constructor: (_) => const FaltistasTab(),
      ),
      SeccionPanel(
        titulo: 'Asistencias',
        icono: Icons.fact_check_outlined,
        constructor: (_) => const AsistenciasTab(),
      ),
      SeccionPanel(
        titulo: 'Faltas del período',
        icono: Icons.event_busy,
        traeBarra: true,
        constructor: (_) => const FaltasPeriodoPage(),
      ),
      SeccionPanel(
        grupo: 'Pagos',
        titulo: 'Salarios',
        icono: Icons.payments_outlined,
        constructor: (_) => const SalariosTab(),
      ),
      SeccionPanel(
        titulo: 'Planilla',
        icono: Icons.request_quote_outlined,
        constructor: (_) => const PlanillaTab(),
      ),
      SeccionPanel(
        grupo: 'Personal',
        titulo: 'Guardias',
        icono: Icons.badge_outlined,
        constructor: (_) => GuardiasTab(rol: widget.perfil.rol),
      ),
      SeccionPanel(
        titulo: 'Supervisores',
        icono: Icons.supervisor_account_outlined,
        constructor: (_) => const PuntualidadTab(),
      ),
      SeccionPanel(
        titulo: 'Expedientes',
        icono: Icons.folder_shared_outlined,
        constructor: (_) => const ExpedientesTab(),
      ),
      SeccionPanel(
        titulo: 'Tipos de documento',
        icono: Icons.folder_copy_outlined,
        traeBarra: true,
        constructor: (_) => const TiposDocumentoPage(),
      ),
      SeccionPanel(
        grupo: 'Ausencias y bajas',
        titulo: 'Reportes por verificar',
        icono: Icons.medical_information_outlined,
        insignia: _reportesPendientes,
        traeBarra: true,
        constructor: (_) => ReportesAusenciaPage(
          titulo: 'Reportes por verificar',
          puedeVerificar: true,
          estadoInicial: 'pendiente',
          alContarPendientes: (n) => _reportesPendientes.value = n,
        ),
      ),
      SeccionPanel(
        titulo: 'Ausencias',
        icono: Icons.event_available,
        traeBarra: true,
        constructor: (_) => const AusenciasPage(puedeEditar: true),
      ),
      SeccionPanel(
        titulo: 'Bajas',
        icono: Icons.person_remove,
        traeBarra: true,
        constructor: (_) => BajasPage(rol: widget.perfil.rol),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    if (context.esEscritorio) return _escritorio();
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
