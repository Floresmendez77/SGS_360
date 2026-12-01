// lib/features/monitoreo/panel_monitoreo_page.dart
// Panel de monitoreo (roles monitoreo y jefe_operaciones, misma vista):
// pestañas Alertas, Visitas de hoy y Guardias.
import 'package:material_ui/material_ui.dart';

import '../auth/auth_service.dart';
import '../auth/boton_salir.dart';
import '../guardias/guardias_tab.dart';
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

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Monitoreo'),
              Text(
                widget.perfil.nombreCompleto,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          actions: const [BotonSalir()],
          bottom: TabBar(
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
              const Tab(text: 'Visitas de hoy'),
              const Tab(text: 'Guardias'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            AlertasTab(pendientes: _pendientes),
            VisitasTab(
              alTocar: (v) => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DetalleVisitaPage(visita: v),
                ),
              ),
            ),
            const GuardiasTab(),
          ],
        ),
      ),
    );
  }
}
