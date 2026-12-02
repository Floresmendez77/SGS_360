// lib/features/rrhh/panel_rrhh_page.dart
// Panel de RRHH: pestañas Tardanzas, Faltistas, Asistencias, Salarios,
// Planilla, Guardias y Supervisores. En la barra: Faltas del período y
// Ausencias (registrar y anular).
import 'package:material_ui/material_ui.dart';

import '../ausencias/ausencias_page.dart';
import '../auth/auth_service.dart';
import '../auth/boton_salir.dart';
import '../auth/titulo_panel.dart';
import '../dotacion/faltistas_tab.dart';
import '../faltas/faltas_periodo_page.dart';
import '../guardias/guardias_tab.dart';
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

  @override
  void dispose() {
    _pendientes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 7,
      child: Scaffold(
        appBar: AppBar(
          title: TituloPanel(seccion: 'RRHH', perfil: widget.perfil),
          actions: [
            IconButton(
              tooltip: 'Faltas del período',
              icon: const Icon(Icons.event_busy),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => const FaltasPeriodoPage()),
              ),
            ),
            IconButton(
              tooltip: 'Ausencias',
              icon: const Icon(Icons.event_available),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => const AusenciasPage(puedeEditar: true),
                ),
              ),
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
          ],
        ),
      ),
    );
  }
}
