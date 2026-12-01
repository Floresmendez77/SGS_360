// lib/features/supervisor/visita_en_curso_page.dart
// Visita en curso: puesto, hora de llegada (del servidor, en hora de
// Honduras), minutos transcurridos, pase de lista y novedades.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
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

  @override
  Widget build(BuildContext context) {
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
          PasarLista(key: _lista, visitaId: v.id, puestoId: v.puestoId),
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
          onPressed: _registrarNovedad,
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
