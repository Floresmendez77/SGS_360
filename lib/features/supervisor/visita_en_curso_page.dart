// lib/features/supervisor/visita_en_curso_page.dart
// Pantalla TEMPORAL de visita en curso: muestra puesto, hora de llegada
// (del servidor, en hora de Honduras) y minutos transcurridos.
// El pase de lista se hará en un paso siguiente.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../auth/boton_salir.dart';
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

  Visita? _visita;
  String? _error;
  Timer? _reloj;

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
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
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
        const SizedBox(height: 24),
        Card(
          color: tema.colorScheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Siguiente paso: pasar lista (pendiente)',
              style: TextStyle(color: tema.colorScheme.onSecondaryContainer),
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
