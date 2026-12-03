// lib/features/rondas/panel_jefe_regional_page.dart
// Panel del jefe regional: pestañas "Mi ronda" (paradas de hoy, iniciar y
// continuar rondas) y "Supervisores" (paradas del día y cumplimiento del
// mes, reutilizando el Paso 11; el servidor limita todo a su región) y
// "Reportes" (sus reportes del día y "Nuevo reporte") y "Documentos de mi
// región" (documentos pendientes de sus guardias, Paso 16).
// Al abrir, si hay una ronda en curso, va directo a ella.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/ubicacion.dart';
import '../auth/auth_service.dart';
import '../auth/boton_salir.dart';
import '../auth/titulo_panel.dart';
import '../expedientes/documentos_alertas_page.dart';
import '../reportes_ausencia/reportes_ausencia_page.dart'
    show BotonMisReportesAusencia;
import '../monitoreo/comunes.dart';
import '../reportes/mis_reportes_tab.dart';
import '../supervisores/puntualidad_tab.dart';
import '../supervisores/supervisores_tab.dart';
import 'escaner_qr_page.dart';
import 'ronda_detalle_page.dart';
import 'ronda_en_curso_page.dart';
import 'ronda_resultado_page.dart';
import 'rondas_service.dart';
import 'rondas_widgets.dart';

class PanelJefeRegionalPage extends StatelessWidget {
  final Perfil perfil;

  const PanelJefeRegionalPage({super.key, required this.perfil});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: TituloPanel(seccion: 'Jefe regional', perfil: perfil),
          actions: const [BotonMisReportesAusencia(), BotonSalir()],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Mi ronda'),
              Tab(text: 'Supervisores'),
              Tab(text: 'Reportes'),
              Tab(text: 'Documentos de mi región'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            MiRondaTab(perfil: perfil),
            const _SupervisoresJefeTab(),
            MisReportesTab(perfil: perfil),
            const DocumentosAlertasVista(miRegion: true),
          ],
        ),
      ),
    );
  }
}

// ---------- Mi ronda ----------

class MiRondaTab extends StatefulWidget {
  final Perfil perfil;

  const MiRondaTab({super.key, required this.perfil});

  @override
  State<MiRondaTab> createState() => _MiRondaTabState();
}

class _MiRondaTabState extends State<MiRondaTab>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const RondasService();

  List<ParadaRonda> _paradas = [];
  bool _cargando = true;
  String? _error;
  String? _progreso; // no nulo mientras se inicia una ronda

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _iniciar();
  }

  Future<void> _iniciar() async {
    // Reanudar una ronda en curso, si la hay.
    try {
      final r = await _servicio.rondaEnCurso();
      if (r != null && mounted) {
        await _abrirRonda(r.rondaId!, r.puestoNombre);
        return; // _abrirRonda ya recarga la lista al volver
      }
    } catch (_) {
      // Si falla, se muestra igual la lista; el error saldrá abajo.
    }
    if (mounted) await _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final l = await _servicio.rondasDelDia(hoyHonduras());
      if (!mounted) return;
      setState(
        () => _paradas = [...l]..sort((a, b) => a.orden.compareTo(b.orden)),
      );
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _abrirRonda(String rondaId, String puestoNombre) async {
    final resultado = await Navigator.of(context).push<ResultadoRonda>(
      MaterialPageRoute(
        builder: (_) =>
            RondaEnCursoPage(rondaId: rondaId, puestoNombre: puestoNombre),
      ),
    );
    if (!mounted) return;
    if (resultado != null) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => RondaResultadoPage(resultado: resultado),
        ),
      );
    }
    if (mounted) await _cargar();
  }

  Future<void> _tocar(ParadaRonda p) async {
    if (p.enCurso && p.rondaId != null) {
      await _abrirRonda(p.rondaId!, p.puestoNombre);
    } else if (p.pendiente) {
      await _hojaIniciar(p);
    } else {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => RondaDetallePage(ronda: p)),
      );
    }
  }

  Future<void> _hojaIniciar(ParadaRonda p) async {
    final iniciar = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) {
        final tema = Theme.of(ctx);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(p.puestoNombre, style: tema.textTheme.headlineSmall),
                const SizedBox(height: 8),
                Text('Hora esperada: ${p.horaEsperada ?? 'sin hora'}'),
                Text(
                  p.puntosTotal == 0
                      ? 'Puntos de control: el servidor no informa puntos.'
                      : 'Puntos de control: ${p.puntosTotal}',
                ),
                Text('Tiempo mínimo: ${p.minutosRequeridos} min'),
                const SizedBox(height: 12),
                const Text(
                  'Se pedirá tu ubicación y luego escanearás el QR del '
                  'puesto.',
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => Navigator.pop(ctx, true),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Iniciar ronda'),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (iniciar == true && mounted) await _iniciarRonda(p);
  }

  Future<void> _iniciarRonda(ParadaRonda p) async {
    setState(() => _progreso = 'Obteniendo ubicación…');
    try {
      final pos = await obtenerPosicion(para: 'iniciar la ronda');
      if (!mounted) return;
      setState(() => _progreso = 'Escanea el QR del puesto…');
      final qr = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => EscanerQrPage(
            titulo: 'QR del puesto',
            instruccion: 'Apunta la cámara al QR del puesto ${p.puestoNombre}.',
          ),
        ),
      );
      if (qr == null || !mounted) return;
      setState(() => _progreso = 'Iniciando ronda…');
      final rondaId = await _servicio.iniciarRonda(
        puestoId: p.puestoId,
        latitud: pos.latitude,
        longitud: pos.longitude,
        qrPuesto: qr,
      );
      if (!mounted) return;
      setState(() => _progreso = null);
      await _abrirRonda(rondaId, p.puestoNombre);
    } catch (e) {
      if (!mounted) return;
      setState(() => _progreso = null);
      await mostrarAviso(
        context,
        titulo: 'No se pudo iniciar la ronda',
        mensaje: mensajeDeError(e),
        icono: Icons.warning_amber,
      );
      if (mounted) await _cargar();
    } finally {
      if (mounted) setState(() => _progreso = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final tema = Theme.of(context);
    final ocupado = _progreso != null;
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
              'Hola, ${widget.perfil.nombreCompleto} · '
              '${fechaCorta(hoyHonduras())}',
              style: tema.textTheme.titleMedium,
            ),
          ),
          if (ocupado) ...[
            const LinearProgressIndicator(),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(_progreso!, textAlign: TextAlign.center),
            ),
          ] else if (_cargando)
            const LinearProgressIndicator(),
          if (_error != null) CajaError(_error!, alReintentar: _cargar),
          if (!_cargando && _error == null && _paradas.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'No tienes rondas programadas para hoy.',
                textAlign: TextAlign.center,
              ),
            ),
          for (final p in _paradas)
            FilaRonda(
              ronda: p,
              mostrarJefe: false,
              alTocar: ocupado ? null : () => _tocar(p),
            ),
        ],
      ),
    );
  }
}

// ---------- Supervisores ----------

/// Paradas del día y cumplimiento del mes (pantallas del Paso 11).
class _SupervisoresJefeTab extends StatefulWidget {
  const _SupervisoresJefeTab();

  @override
  State<_SupervisoresJefeTab> createState() => _SupervisoresJefeTabState();
}

class _SupervisoresJefeTabState extends State<_SupervisoresJefeTab> {
  int _vista = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(
                  value: 0,
                  icon: Icon(Icons.today),
                  label: Text('Paradas del día'),
                ),
                ButtonSegment(
                  value: 1,
                  icon: Icon(Icons.insights),
                  label: Text('Cumplimiento'),
                ),
              ],
              selected: {_vista},
              onSelectionChanged: (s) => setState(() => _vista = s.first),
            ),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _vista,
            children: const [SupervisoresTab(), PuntualidadTab()],
          ),
        ),
      ],
    );
  }
}
