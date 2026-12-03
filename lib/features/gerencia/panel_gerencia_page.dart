// lib/features/gerencia/panel_gerencia_page.dart
// Panel de Gerencia: pestaña Hoy (tarjetas de faltantes de hoy, bajas del
// mes (abre la pantalla de Bajas), dotación
// completa / incompleta, cumplimiento de supervisores y rondas de jefes
// regionales), Planilla en lectura (sin cerrar y sin Salarios) y
// Llamados de atención en lectura. En la barra: Mapa, Faltas del período y
// Ausencias (solo lectura) y Documentos (pendientes por región, Paso 16).
// El servidor también debe negar fijar_salario y cerrar_planilla a este
// rol; la app solo no ofrece esas acciones.
// En escritorio (más de 1100 px) todo va en el menú lateral y la pestaña
// Hoy es una cuadrícula de tarjetas (Paso 17).
import 'package:material_ui/material_ui.dart';

import '../../core/responsivo.dart';
import '../ausencias/ausencias_page.dart';
import '../auth/auth_service.dart';
import '../auth/boton_salir.dart';
import '../auth/titulo_panel.dart';
import '../bajas/bajas_mes_card.dart';
import '../dotacion/resumen_dotacion_card.dart';
import '../expedientes/documentos_alertas_page.dart';
import '../faltas/faltantes_card.dart';
import '../faltas/faltas_periodo_page.dart';
import '../llamados/llamados_tab.dart';
import '../mapa/mapa_page.dart';
import '../panel/panel_escritorio.dart';
import '../rondas/rondas_jefes_card.dart';
import '../rrhh/planilla_tab.dart';
import '../supervisores/cumplimiento_card.dart';

class PanelGerenciaPage extends StatelessWidget {
  final Perfil perfil;

  const PanelGerenciaPage({super.key, required this.perfil});

  static const _tarjetasHoy = [
    FaltantesCard(),
    BajasMesCard(),
    ResumenDotacionCard(),
    CumplimientoSupervisoresCard(),
    RondasJefesCard(),
  ];

  @override
  Widget build(BuildContext context) {
    if (context.esEscritorio) {
      return PanelEscritorio(
        perfil: perfil,
        seccion: 'Gerencia',
        secciones: [
          SeccionPanel(
            titulo: 'Hoy',
            icono: Icons.dashboard_outlined,
            constructor: (_) => SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: CuadriculaTarjetas(maxColumnas: 3, children: _tarjetasHoy),
            ),
          ),
          SeccionPanel(
            titulo: 'Mapa',
            icono: Icons.map_outlined,
            traeBarra: true,
            constructor: (_) => const MapaPage(),
          ),
          SeccionPanel(
            titulo: 'Planilla',
            icono: Icons.request_quote_outlined,
            constructor: (_) => const PlanillaTab(soloLectura: true),
          ),
          SeccionPanel(
            titulo: 'Llamados',
            icono: Icons.campaign_outlined,
            constructor: (_) => const LlamadosTab(),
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
            traeBarra: true,
            constructor: (_) => const AusenciasPage(),
          ),
          SeccionPanel(
            titulo: 'Documentos',
            icono: Icons.folder_shared_outlined,
            constructor: (_) => const DocumentosAlertasVista(),
          ),
        ],
      );
    }
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: TituloPanel(seccion: 'Gerencia', perfil: perfil),
          actions: [
            IconButton(
              tooltip: 'Mapa',
              icon: const Icon(Icons.map_outlined),
              onPressed: () => Navigator.of(
                context,
              ).push<void>(MaterialPageRoute(builder: (_) => const MapaPage())),
            ),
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
                MaterialPageRoute(builder: (_) => const AusenciasPage()),
              ),
            ),
            IconButton(
              tooltip: 'Documentos',
              icon: const Icon(Icons.folder_shared_outlined),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => const DocumentosAlertasPage(),
                ),
              ),
            ),
            const BotonSalir(),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Hoy'),
              Tab(text: 'Planilla'),
              Tab(text: 'Llamados'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ListView(
              padding: const EdgeInsets.all(12),
              children: [CuadriculaTarjetas(children: _tarjetasHoy)],
            ),
            const PlanillaTab(soloLectura: true),
            const LlamadosTab(),
          ],
        ),
      ),
    );
  }
}
