// lib/features/administracion/panel_administracion_page.dart
// Panel del rol "administracion": pestañas Planilla (por región, exportar
// Excel y PDF, cerrar planilla), Bajas (resumen y lista, sin reactivar) y
// Ausencias (ausencias registradas y reportes de incapacidad o
// fallecimiento, solo lectura) y Expedientes (solo lectura, Paso 16). En la barra: Faltas del período y Faltantes
// de hoy.
// En escritorio (más de 1100 px) todo va en el menú lateral (Paso 17).
// Paso 17b: "Inicio" es la primera opción y la que abre al entrar; menú:
// Inicio, Planilla, Bajas, Faltas del período, Ausencias, Reportes de
// ausencia, Expedientes (solo lectura) y Documentos.
import 'package:material_ui/material_ui.dart';

import '../../core/responsivo.dart';
import '../ausencias/ausencias_page.dart';
import '../auth/auth_service.dart';
import '../auth/boton_salir.dart';
import '../auth/titulo_panel.dart';
import '../bajas/bajas_page.dart';
import '../expedientes/documentos_alertas_page.dart';
import '../expedientes/expedientes_tab.dart';
import '../faltas/faltantes_card.dart';
import '../faltas/faltas_periodo_page.dart';
import '../panel/panel_escritorio.dart';
import '../reportes_ausencia/reportes_ausencia_page.dart';
import 'inicio_admin_page.dart';
import 'planilla_admin_tab.dart';

class PanelAdministracionPage extends StatelessWidget {
  final Perfil perfil;

  const PanelAdministracionPage({super.key, required this.perfil});

  void _abrir(BuildContext context, Widget pagina) =>
      Navigator.of(context)
          .push<void>(MaterialPageRoute(builder: (_) => pagina));

  @override
  Widget build(BuildContext context) {
    if (context.esEscritorio) {
      return PanelEscritorio(
        perfil: perfil,
        seccion: 'Administración',
        secciones: [
          SeccionPanel(
            titulo: 'Inicio',
            icono: Icons.dashboard_outlined,
            constructor: (_) => const InicioAdminPage(),
          ),
          SeccionPanel(
            titulo: 'Planilla',
            icono: Icons.request_quote_outlined,
            constructor: (_) => const PlanillaAdminTab(),
          ),
          SeccionPanel(
            titulo: 'Bajas',
            icono: Icons.person_remove,
            constructor: (_) => BajasPage(rol: perfil.rol, embebida: true),
          ),
          SeccionPanel(
            titulo: 'Faltas del período',
            icono: Icons.event_busy,
            traeBarra: true,
            constructor: (_) => const FaltasPeriodoPage(),
          ),
          SeccionPanel(
            titulo: 'Ausencias',
            icono: Icons.event_available,
            constructor: (_) => const AusenciasPage(embebida: true),
          ),
          SeccionPanel(
            titulo: 'Reportes de ausencia',
            icono: Icons.medical_information_outlined,
            constructor: (_) => const ReportesAusenciaPage(embebida: true),
          ),
          SeccionPanel(
            titulo: 'Expedientes',
            icono: Icons.folder_shared_outlined,
            constructor: (_) => const ExpedientesTab(soloLectura: true),
          ),
          SeccionPanel(
            titulo: 'Documentos',
            icono: Icons.assignment_late_outlined,
            constructor: (_) => const DocumentosAlertasVista(),
          ),
        ],
      );
    }
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: TituloPanel(seccion: 'Administración', perfil: perfil),
          actions: [
            IconButton(
              tooltip: 'Faltas del período',
              icon: const Icon(Icons.event_busy),
              onPressed: () => _abrir(context, const FaltasPeriodoPage()),
            ),
            IconButton(
              tooltip: 'Documentos pendientes',
              icon: const Icon(Icons.assignment_late_outlined),
              onPressed: () => _abrir(context, const DocumentosAlertasPage()),
            ),
            const BotonSalir(),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Inicio'),
              Tab(text: 'Planilla'),
              Tab(text: 'Bajas'),
              Tab(text: 'Ausencias'),
              Tab(text: 'Expedientes'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            const InicioAdminPage(),
            const PlanillaAdminTab(),
            BajasPage(rol: perfil.rol, embebida: true),
            const _AusenciasLectura(),
            const ExpedientesTab(soloLectura: true),
          ],
        ),
      ),
    );
  }
}

/// "Faltantes de hoy" en pantalla completa (la tarjeta del Paso 13).
class FaltantesHoyPage extends StatelessWidget {
  const FaltantesHoyPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Faltantes de hoy')),
    body: ListView(
      padding: const EdgeInsets.all(12),
      children: const [FaltantesCard()],
    ),
  );
}

class _AusenciasLectura extends StatelessWidget {
  const _AusenciasLectura();

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Material(
            color: esquema.surfaceContainerLow,
            child: const TabBar(
              tabs: [
                Tab(text: 'Registradas'),
                Tab(text: 'Reportes'),
              ],
            ),
          ),
          const Expanded(
            child: TabBarView(
              children: [
                AusenciasPage(embebida: true),
                ReportesAusenciaPage(embebida: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
