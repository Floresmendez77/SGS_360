// lib/features/gerencia/panel_gerencia_page.dart
// Panel de Gerencia: SOLO la pestaña Planilla, en lectura (sin cerrar y sin
// Salarios). El servidor también debe negar fijar_salario y cerrar_planilla
// a este rol; la app solo no ofrece esas acciones.
import 'package:material_ui/material_ui.dart';

import '../auth/auth_service.dart';
import '../auth/boton_salir.dart';
import '../rrhh/planilla_tab.dart';

class PanelGerenciaPage extends StatelessWidget {
  final Perfil perfil;

  const PanelGerenciaPage({super.key, required this.perfil});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 1,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Gerencia'),
              Text(
                perfil.nombreCompleto,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          actions: const [BotonSalir()],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [Tab(text: 'Planilla')],
          ),
        ),
        body: const TabBarView(children: [PlanillaTab(soloLectura: true)]),
      ),
    );
  }
}
