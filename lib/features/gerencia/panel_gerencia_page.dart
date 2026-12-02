// lib/features/gerencia/panel_gerencia_page.dart
// Panel de Gerencia: pestaña Dotación (tarjeta con puestos completos /
// incompletos de hoy), Planilla en lectura (sin cerrar y sin Salarios) y
// Llamados de atención en lectura.
// El servidor también debe negar fijar_salario y cerrar_planilla a este
// rol; la app solo no ofrece esas acciones.
import 'package:material_ui/material_ui.dart';

import '../auth/auth_service.dart';
import '../auth/boton_salir.dart';
import '../auth/titulo_panel.dart';
import '../dotacion/resumen_dotacion_card.dart';
import '../llamados/llamados_tab.dart';
import '../rrhh/planilla_tab.dart';

class PanelGerenciaPage extends StatelessWidget {
  final Perfil perfil;

  const PanelGerenciaPage({super.key, required this.perfil});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: TituloPanel(seccion: 'Gerencia', perfil: perfil),
          actions: const [BotonSalir()],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Dotación'),
              Tab(text: 'Planilla'),
              Tab(text: 'Llamados'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ListView(
              padding: const EdgeInsets.all(12),
              children: const [ResumenDotacionCard()],
            ),
            const PlanillaTab(soloLectura: true),
            const LlamadosTab(),
          ],
        ),
      ),
    );
  }
}
