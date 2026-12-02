// lib/features/supervisor/visita_en_curso_page.dart
// Visita en curso: puesto, hora de llegada (del servidor, en hora de
// Honduras), minutos transcurridos, pase de lista, novedades y
// "Terminar visita" (el servidor decide si queda completa o incompleta).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/ubicacion.dart';
import '../auth/boton_salir.dart';
import 'novedad_page.dart';
import 'novedades_service.dart';
import 'pasar_lista.dart';
import 'ruta_service.dart';

class VisitaEnCursoPage extends StatefulWidget {
  final String visitaId;
  final String puestoNombre;

  const VisitaEnCursoPage({
    super.key,
    required this.visitaId,
    required this.puestoNombre,
  });

  @override
  State<VisitaEnCursoPage> createState() => _VisitaEnCursoPageState();
}

class _VisitaEnCursoPageState extends State<VisitaEnCursoPage> {
  final _servicio = const RutaService();
  final _novedadesServicio = const NovedadesService();

  Visita? _visita;
  String? _error;
  Timer? _reloj;
  final _lista = GlobalKey<PasarListaState>();

  List<Novedad> _novedades = [];
  String? _errorNovedades;

  String? _progresoTerminar; // no nulo mientras se termina la visita
  String? _errorTerminar;

  bool get _terminando => _progresoTerminar != null;

  @override
  void initState() {
    super.initState();
    _cargar();
    // Redibuja cada 15 s para actualizar los minutos transcurridos.
    _reloj = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    try {
      final v = await _servicio.obtenerVisita(widget.visitaId);
      if (mounted) setState(() => _visita = v);
      await Future.wait([
        ?_lista.currentState?.recargar(),
        _cargarNovedades(),
      ]);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    }
  }

  Future<void> _cargarNovedades() async {
    try {
      final n = await _novedadesServicio.listar(widget.visitaId);
      if (mounted) {
        setState(() {
          _novedades = n;
          _errorNovedades = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _errorNovedades = mensajeDeError(e));
    }
  }

  Future<void> _registrarNovedad() async {
    final guardada = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => NovedadPage(visitaId: widget.visitaId),
      ),
    );
    if (guardada == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Novedad registrada.')));
      await _cargarNovedades();
    }
  }

  // ---------- Terminar visita ----------

  Future<void> _terminar() async {
    // Aviso previo con el conteo de la app; quien decide es el servidor.
    final faltan = _lista.currentState?.sinMarcar ?? 0;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Terminar visita'),
        content: Text(
          faltan > 0
              ? 'Faltan $faltan guardia(s) en turno por marcar. El servidor no '
                    'permite terminar la visita hasta marcarlos.\n\n'
                    '¿Intentar terminar de todos modos?'
              : 'Se tomará tu ubicación actual para registrar la salida.\n\n'
                    '¿Terminar la visita?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Terminar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    setState(() {
      _progresoTerminar = 'Obteniendo ubicación…';
      _errorTerminar = null;
    });
    try {
      final pos = await obtenerPosicion(para: 'terminar la visita');
      if (!mounted) return;
      setState(() => _progresoTerminar = 'Terminando visita…');
      await _servicio.terminarVisita(
        visitaId: widget.visitaId,
        latitud: pos.latitude,
        longitud: pos.longitude,
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorTerminar = mensajeDeError(e);
          _progresoTerminar = null;
        });
        // Por si el error fue por guardias sin marcar: actualizar la lista.
        await _lista.currentState?.recargar();
      }
      return;
    }

    // La visita ya terminó en el servidor: leer y mostrar el estado real.
    if (!mounted) return;
    setState(() => _progresoTerminar = 'Leyendo resultado…');
    ResultadoVisita? resultado;
    try {
      resultado = await _servicio.resultadoVisita(widget.visitaId);
    } catch (_) {
      resultado = null; // se avisa abajo; la visita ya quedó terminada
    }
    if (!mounted) return;
    setState(() => _progresoTerminar = null);
    await _mostrarResultado(resultado);
    if (mounted) Navigator.of(context).pop(); // la ruta se recarga al volver
  }

  Future<void> _mostrarResultado(ResultadoVisita? r) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        final esquema = Theme.of(context).colorScheme;
        final List<Widget> cuerpo;
        if (r == null) {
          cuerpo = const [
            Text(
              'La visita se terminó, pero no se pudo leer el resultado. '
              'Revisa tu internet; lo verás en la ruta del día.',
            ),
          ];
        } else {
          cuerpo = [
            for (final d in r.detalles)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      d.cumple ? Icons.check_circle : Icons.cancel,
                      color: d.cumple ? esquema.primary : esquema.error,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(d.texto)),
                  ],
                ),
              ),
            if (r.detalles.isEmpty) const Text('Sin datos de permanencia.'),
          ];
        }
        return AlertDialog(
          icon: Icon(
            r == null
                ? Icons.info_outline
                : r.completa
                ? Icons.verified
                : Icons.warning_amber,
            color: r == null || r.completa ? esquema.primary : esquema.error,
          ),
          title: Text(r?.titulo ?? 'Visita terminada'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: cuerpo,
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Volver a la ruta'),
            ),
          ],
        );
      },
    );
  }

  // ---------- Interfaz ----------

  @override
  Widget build(BuildContext context) {
    final enCurso = _visita?.enCurso ?? false;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Visita en curso'),
        actions: const [BotonSalir()],
      ),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [_contenido(context)],
        ),
      ),
      bottomNavigationBar: enCurso ? _barraTerminar(context) : null,
    );
  }

  Widget _barraTerminar(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_errorTerminar != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: esquema.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _errorTerminar!,
                  style: TextStyle(color: esquema.onErrorContainer),
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (_terminando) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 4),
              Text(_progresoTerminar!, textAlign: TextAlign.center),
              const SizedBox(height: 8),
            ],
            FilledButton.icon(
              onPressed: _terminando ? null : _terminar,
              icon: const Icon(Icons.logout),
              label: const Text('Terminar visita'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _contenido(BuildContext context) {
    final tema = Theme.of(context);
    if (_error != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_error!, style: TextStyle(color: tema.colorScheme.error)),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: _cargar, child: const Text('Reintentar')),
        ],
      );
    }
    final v = _visita;
    if (v == null) {
      return const Padding(
        padding: EdgeInsets.only(top: 48),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final minutos = DateTime.now().toUtc().difference(v.llegadaEn).inMinutes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.puestoNombre, style: tema.textTheme.headlineSmall),
        const SizedBox(height: 16),
        _dato(context, Icons.login, 'Llegada', horaHonduras(v.llegadaEn)),
        _dato(
          context,
          Icons.timer_outlined,
          'Tiempo en el puesto',
          '${minutos < 0 ? 0 : minutos} min',
        ),
        if (!v.enCurso) _dato(context, Icons.info_outline, 'Estado', v.estado),
        if (v.enCurso) ...[
          const SizedBox(height: 16),
          PasarLista(
            key: _lista,
            visitaId: v.id,
            puestoId: v.puestoId,
            puestoNombre: widget.puestoNombre,
          ),
          const SizedBox(height: 24),
          _seccionNovedades(context),
        ],
      ],
    );
  }

  Widget _seccionNovedades(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Novedades', style: tema.textTheme.titleLarge),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _terminando ? null : _registrarNovedad,
          icon: const Icon(Icons.edit_note),
          label: const Text('Registrar novedad'),
        ),
        const SizedBox(height: 8),
        if (_errorNovedades != null)
          Text(_errorNovedades!, style: TextStyle(color: esquema.error))
        else if (_novedades.isEmpty)
          const Text('Sin novedades en esta visita.'),
        for (final n in _novedades)
          Card(
            color: n.grave ? esquema.errorContainer : null,
            child: ListTile(
              leading: Icon(
                n.grave ? Icons.warning_amber : Icons.notes,
                color: n.grave ? esquema.onErrorContainer : null,
              ),
              title: Text(
                n.texto,
                style: n.grave
                    ? TextStyle(color: esquema.onErrorContainer)
                    : null,
              ),
              subtitle: Text(
                [
                  if (n.momento != null) horaHonduras(n.momento!),
                  if (n.grave) 'Grave',
                  if (n.conFoto) 'Con foto',
                ].join(' · '),
                style: n.grave
                    ? TextStyle(color: esquema.onErrorContainer)
                    : null,
              ),
            ),
          ),
      ],
    );
  }

  Widget _dato(
    BuildContext context,
    IconData icono,
    String etiqueta,
    String valor,
  ) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icono),
      title: Text(etiqueta),
      trailing: Text(valor, style: Theme.of(context).textTheme.titleMedium),
    );
  }
}
