// lib/features/supervisor/ruta_page.dart
// "Ruta de hoy" del supervisor. Al abrir, si hay una visita en curso, la
// reanuda directamente en "Visita en curso".
import 'package:material_ui/material_ui.dart';

import '../../core/tema.dart';
import '../../core/errores.dart';
import '../auth/auth_service.dart';
import '../auth/boton_salir.dart';
import '../reportes_ausencia/reportes_ausencia_page.dart'
    show BotonMisReportesAusencia;
import '../auth/titulo_panel.dart';
import 'llegada_page.dart';
import 'ruta_service.dart';
import 'visita_en_curso_page.dart';

class RutaPage extends StatefulWidget {
  final Perfil perfil;

  const RutaPage({super.key, required this.perfil});

  @override
  State<RutaPage> createState() => _RutaPageState();
}

class _RutaPageState extends State<RutaPage> {
  final _servicio = const RutaService();

  List<Parada> _paradas = [];
  bool _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _iniciar();
  }

  Future<void> _iniciar() async {
    // Reanudar una visita en curso, si la hay.
    try {
      final visita = await _servicio.visitaEnCurso();
      if (visita != null && mounted) {
        await _abrirVisita(visita.id, visita.puestoNombre);
        return; // _abrirVisita ya recarga la ruta al volver
      }
    } catch (_) {
      // Si falla, se muestra igual la ruta; el error de red saldrá abajo.
    }
    await _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final paradas = await _servicio.rutaDeHoy();
      if (!mounted) return;
      setState(() => _paradas = paradas);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _abrirVisita(String visitaId, String puestoNombre) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            VisitaEnCursoPage(visitaId: visitaId, puestoNombre: puestoNombre),
      ),
    );
    if (mounted) await _cargar();
  }

  Future<void> _tocarParada(Parada p) async {
    switch (p.estado) {
      case EstadoParada.pendiente:
        final visitaId = await Navigator.of(context).push<String>(
          MaterialPageRoute(builder: (_) => LlegadaPage(parada: p)),
        );
        if (!mounted) return;
        if (visitaId != null) {
          await _abrirVisita(visitaId, p.puestoNombre);
        } else {
          await _cargar();
        }
      case EstadoParada.enCurso:
        if (p.visitaId != null) await _abrirVisita(p.visitaId!, p.puestoNombre);
      case EstadoParada.completa:
      case EstadoParada.incompleta:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Visita ${p.estado.texto.toLowerCase()}.')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TituloPanel(seccion: 'Ruta de hoy', perfil: widget.perfil),
        actions: const [BotonMisReportesAusencia(), BotonSalir()],
      ),
      body: RefreshIndicator(onRefresh: _cargar, child: _contenido(context)),
    );
  }

  Widget _contenido(BuildContext context) {
    if (_cargando && _paradas.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    final tema = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text(
            'Hola, ${widget.perfil.nombreCompleto}',
            style: tema.textTheme.titleMedium,
          ),
        ),
        if (_error != null)
          Card(
            color: tema.colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _error!,
                style: TextStyle(color: tema.colorScheme.onErrorContainer),
              ),
            ),
          )
        else if (_paradas.isEmpty)
          const Padding(
            padding: EdgeInsets.all(4),
            child: Text('No tienes ruta asignada para hoy.'),
          ),
        for (final p in _paradas) _tarjeta(context, p),
      ],
    );
  }

  Widget _tarjeta(BuildContext context, Parada p) {
    final esquema = Theme.of(context).colorScheme;
    final est = context.estados;
    final (Color fondo, Color texto) = switch (p.estado) {
      EstadoParada.pendiente => (est.neutroFondo, est.neutroTexto),
      EstadoParada.enCurso => (
        esquema.primaryContainer,
        esquema.onPrimaryContainer,
      ),
      EstadoParada.completa => (est.okFondo, est.okTexto),
      EstadoParada.incompleta => (est.alertaFondo, est.alertaTexto),
    };
    return Card(
      child: ListTile(
        leading: CircleAvatar(child: Text('${p.orden}')),
        title: Text(p.puestoNombre),
        trailing: Chip(
          label: Text(p.estado.texto, style: TextStyle(color: texto)),
          backgroundColor: fondo,
          side: BorderSide.none,
        ),
        onTap: _cargando ? null : () => _tocarParada(p),
      ),
    );
  }
}
