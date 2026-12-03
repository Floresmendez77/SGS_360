// lib/features/monitoreo/panel_monitoreo_page.dart
// Panel de monitoreo (roles monitoreo y jefe_operaciones, misma vista):
// pestañas Alertas, Dotación, Supervisores, Rondas, Reportes de jefes,
// Visitas de hoy y Guardias. En la barra: Mapa, Administración y el menú
// con Ausencias y Reportes de ausencia (solo lectura), Bajas (con "Revisar
// bajas"; jefe_operaciones también reactiva) y, para jefe_operaciones,
// Faltas del período, y Documentos (pendientes por región, Paso 16).
// En escritorio (más de 1100 px) todo va en el menú lateral (Paso 17).
import 'package:material_ui/material_ui.dart';

import '../../core/responsivo.dart';
import '../admin/admin_page.dart';
import '../ausencias/ausencias_page.dart';
import '../auth/auth_service.dart';
import '../auth/boton_salir.dart';
import '../auth/titulo_panel.dart';
import '../bajas/bajas_page.dart';
import '../dotacion/dotacion_service.dart' show puedeFijarDotacion;
import '../dotacion/dotacion_tab.dart';
import '../expedientes/documentos_alertas_page.dart';
import '../faltas/faltas_periodo_page.dart';
import '../guardias/guardias_tab.dart';
import '../mapa/mapa_page.dart';
import '../panel/panel_escritorio.dart';
import '../reportes/reportes_jefes_tab.dart';
import '../reportes_ausencia/reportes_ausencia_page.dart';
import '../rondas/rondas_tab.dart';
import '../supervisores/supervisores_tab.dart';
import 'alertas_tab.dart';
import 'detalle_visita_page.dart';
import 'visitas_tab.dart';

class PanelMonitoreoPage extends StatefulWidget {
  final Perfil perfil;

  const PanelMonitoreoPage({super.key, required this.perfil});

  @override
  State<PanelMonitoreoPage> createState() => _PanelMonitoreoPageState();
}

class _PanelMonitoreoPageState extends State<PanelMonitoreoPage> {
  final _pendientes = ValueNotifier<int>(0);

  @override
  void dispose() {
    _pendientes.dispose();
    super.dispose();
  }

  void _abrir(Widget pagina) {
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => pagina));
  }

  Widget _escritorio() {
    final rol = widget.perfil.rol;
    return PanelEscritorio(
      perfil: widget.perfil,
      seccion: widget.perfil.rolLegible,
      secciones: [
        SeccionPanel(
          grupo: 'Operación',
          titulo: 'Alertas',
          icono: Icons.notifications_active_outlined,
          insignia: _pendientes,
          constructor: (_) => AlertasTab(pendientes: _pendientes),
        ),
        SeccionPanel(
          titulo: 'Dotación',
          icono: Icons.groups_outlined,
          constructor: (_) => DotacionTab(puedeFijar: puedeFijarDotacion(rol)),
        ),
        SeccionPanel(
          titulo: 'Mapa',
          icono: Icons.map_outlined,
          traeBarra: true,
          constructor: (_) => const MapaPage(),
        ),
        SeccionPanel(
          titulo: 'Visitas de hoy',
          icono: Icons.place_outlined,
          constructor: (ctx) => VisitasTab(
            alTocar: (v) => Navigator.of(ctx).push(
              MaterialPageRoute<void>(
                builder: (_) => DetalleVisitaPage(visita: v),
              ),
            ),
          ),
        ),
        SeccionPanel(
          titulo: 'Supervisores',
          icono: Icons.supervisor_account_outlined,
          constructor: (_) => const SupervisoresTab(),
        ),
        SeccionPanel(
          titulo: 'Rondas',
          icono: Icons.route_outlined,
          constructor: (_) => const RondasTab(),
        ),
        SeccionPanel(
          titulo: 'Reportes de jefes',
          icono: Icons.assignment_outlined,
          constructor: (_) => const ReportesJefesTab(),
        ),
        SeccionPanel(
          grupo: 'Personal',
          titulo: 'Guardias',
          icono: Icons.badge_outlined,
          constructor: (_) => GuardiasTab(rol: rol),
        ),
        SeccionPanel(
          titulo: 'Documentos',
          icono: Icons.folder_shared_outlined,
          constructor: (_) => const DocumentosAlertasVista(),
        ),
        SeccionPanel(
          titulo: 'Ausencias',
          icono: Icons.event_available,
          traeBarra: true,
          constructor: (_) => const AusenciasPage(),
        ),
        SeccionPanel(
          titulo: 'Reportes de ausencia',
          icono: Icons.medical_information_outlined,
          traeBarra: true,
          constructor: (_) =>
              const ReportesAusenciaPage(titulo: 'Reportes de ausencia'),
        ),
        SeccionPanel(
          titulo: 'Bajas',
          icono: Icons.person_remove,
          traeBarra: true,
          constructor: (_) => BajasPage(rol: rol),
        ),
        if (rol == 'jefe_operaciones')
          SeccionPanel(
            titulo: 'Faltas del período',
            icono: Icons.event_busy,
            traeBarra: true,
            constructor: (_) => const FaltasPeriodoPage(),
          ),
        SeccionPanel(
          grupo: 'Configuración',
          titulo: 'Administración',
          icono: Icons.admin_panel_settings_outlined,
          traeBarra: true,
          constructor: (_) => const AdminPage(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (context.esEscritorio) return _escritorio();
    return DefaultTabController(
      length: 7,
      child: Scaffold(
        appBar: AppBar(
          title: TituloPanel(seccion: 'Monitoreo', perfil: widget.perfil),
          actions: [
            IconButton(
              tooltip: 'Mapa',
              icon: const Icon(Icons.map_outlined),
              onPressed: () => Navigator.of(
                context,
              ).push<void>(MaterialPageRoute(builder: (_) => const MapaPage())),
            ),
            IconButton(
              tooltip: 'Administración',
              icon: const Icon(Icons.admin_panel_settings_outlined),
              onPressed: () => _abrir(const AdminPage()),
            ),
            PopupMenuButton<Widget>(
              tooltip: 'Más opciones',
              onSelected: _abrir,
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: AusenciasPage(),
                  child: ListTile(
                    leading: Icon(Icons.event_available),
                    title: Text('Ausencias'),
                  ),
                ),
                const PopupMenuItem(
                  value: ReportesAusenciaPage(titulo: 'Reportes de ausencia'),
                  child: ListTile(
                    leading: Icon(Icons.medical_information_outlined),
                    title: Text('Reportes de ausencia'),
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
                  value: DocumentosAlertasPage(),
                  child: ListTile(
                    leading: Icon(Icons.folder_shared_outlined),
                    title: Text('Documentos'),
                  ),
                ),
                if (widget.perfil.rol == 'jefe_operaciones')
                  const PopupMenuItem(
                    value: FaltasPeriodoPage(),
                    child: ListTile(
                      leading: Icon(Icons.event_busy),
                      title: Text('Faltas del período'),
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
                    child: const Text('Alertas'),
                  ),
                ),
              ),
              const Tab(text: 'Dotación'),
              const Tab(text: 'Supervisores'),
              const Tab(text: 'Rondas'),
              const Tab(text: 'Reportes de jefes'),
              const Tab(text: 'Visitas de hoy'),
              const Tab(text: 'Guardias'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            AlertasTab(pendientes: _pendientes),
            DotacionTab(puedeFijar: puedeFijarDotacion(widget.perfil.rol)),
            const SupervisoresTab(),
            const RondasTab(),
            const ReportesJefesTab(),
            VisitasTab(
              alTocar: (v) => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DetalleVisitaPage(visita: v),
                ),
              ),
            ),
            GuardiasTab(rol: widget.perfil.rol),
          ],
        ),
      ),
    );
  }
}
