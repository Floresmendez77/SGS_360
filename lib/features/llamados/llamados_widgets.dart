// lib/features/llamados/llamados_widgets.dart
// Piezas de llamados de atención: flujo para registrar uno (motivo →
// servidor → mensaje VERBAL/ESCRITO), tarjeta de resumen y la sección de
// historial del guardia.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/tema.dart';
import '../monitoreo/comunes.dart';
import '../rrhh/dialogo_motivo.dart';
import 'llamados_service.dart';

/// Pide el motivo, registra el llamado y muestra el resultado. Devuelve el
/// tipo registrado ('verbal' o 'escrito'), o null si se canceló. Si el
/// servidor rechaza, lanza el error (quien llama lo muestra).
Future<String?> registrarLlamadoConDialogo(
  BuildContext context, {
  required String guardiaId,
  required String guardiaNombre,
  String? asistenciaId,
  String? detalle,
  ResumenLlamados? resumen,
}) async {
  final motivo = await pedirMotivoYConfirmar(
    context,
    titulo: 'Llamado de atención',
    resumen:
        'Vas a registrar un llamado de atención a $guardiaNombre.'
        '${detalle == null ? '' : '\n$detalle'}',
    ayuda: resumen == null ? null : textoResumenLlamados(resumen),
    textoBoton: 'Registrar llamado',
  );
  if (motivo == null || !context.mounted) return null;
  final tipo = await const LlamadosService().registrar(
    guardiaId: guardiaId,
    motivo: motivo,
    asistenciaId: asistenciaId,
  );
  if (!context.mounted) return tipo;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(
        tipo == 'escrito' ? Icons.description : Icons.record_voice_over,
      ),
      title: const Text('Llamado registrado'),
      content: Text(mensajeLlamadoRegistrado(tipo)),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Aceptar'),
        ),
      ],
    ),
  );
  return tipo;
}

/// Tarjeta "Llamados de atención" con "Verbales: X de 3 · El próximo será".
class ResumenLlamadosCard extends StatelessWidget {
  final ResumenLlamados? resumen;
  final String? error;
  final VoidCallback? alReintentar;

  const ResumenLlamadosCard({
    super.key,
    required this.resumen,
    this.error,
    this.alReintentar,
  });

  @override
  Widget build(BuildContext context) {
    if (error != null) return CajaError(error!, alReintentar: alReintentar);
    final r = resumen;
    if (r == null) return const LinearProgressIndicator();
    final tema = Theme.of(context);
    final est = context.estados;
    final escrito = r.proximoTipo == 'escrito';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Llamados de atención', style: tema.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(textoResumenLlamados(r)),
            Text('Escritos: ${r.escritos}'),
            if (escrito)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'El próximo llamado será ESCRITO (ya tiene '
                  '$maxVerbales verbales en $diasVentanaLlamados días).',
                  style: TextStyle(color: est.alertaTexto),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Resumen + historial de llamados de un guardia, y "Nuevo llamado" si
/// `puedeRegistrar` (rrhh y jefe_operaciones; gerencia solo lectura).
class LlamadosGuardiaSeccion extends StatefulWidget {
  final String guardiaId;
  final String guardiaNombre;
  final bool puedeRegistrar;

  const LlamadosGuardiaSeccion({
    super.key,
    required this.guardiaId,
    required this.guardiaNombre,
    required this.puedeRegistrar,
  });

  @override
  State<LlamadosGuardiaSeccion> createState() => _LlamadosGuardiaSeccionState();
}

class _LlamadosGuardiaSeccionState extends State<LlamadosGuardiaSeccion> {
  final _servicio = const LlamadosService();
  ResumenLlamados? _resumen;
  List<Llamado>? _historial;
  String? _error;
  bool _enviando = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    try {
      final r = await Future.wait([
        _servicio.resumen(widget.guardiaId),
        _servicio.historial(widget.guardiaId),
      ]);
      if (!mounted) return;
      setState(() {
        _resumen = r[0] as ResumenLlamados;
        _historial = r[1] as List<Llamado>;
      });
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    }
  }

  Future<void> _nuevo() async {
    setState(() => _enviando = true);
    try {
      final tipo = await registrarLlamadoConDialogo(
        context,
        guardiaId: widget.guardiaId,
        guardiaNombre: widget.guardiaNombre,
        resumen: _resumen,
      );
      if (tipo != null && mounted) await _cargar();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(mensajeDeError(e))));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final h = _historial;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResumenLlamadosCard(
          resumen: _resumen,
          error: _error,
          alReintentar: _cargar,
        ),
        if (widget.puedeRegistrar) ...[
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: _enviando || _resumen == null ? null : _nuevo,
            icon: const Icon(Icons.record_voice_over),
            label: const Text('Nuevo llamado'),
          ),
        ],
        const SizedBox(height: 8),
        Text('Historial de llamados', style: tema.textTheme.titleSmall),
        if (h != null && h.isEmpty)
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text('Sin llamados de atención.'),
          ),
        for (final l in h ?? const <Llamado>[]) FilaLlamado(llamado: l),
      ],
    );
  }
}

/// Una fila del historial: fecha, tipo y motivo.
class FilaLlamado extends StatelessWidget {
  final Llamado llamado;
  final String? guardia;
  final VoidCallback? alTocar;

  const FilaLlamado({
    super.key,
    required this.llamado,
    this.guardia,
    this.alTocar,
  });

  @override
  Widget build(BuildContext context) {
    final est = context.estados;
    final l = llamado;
    final (Color fondo, Color texto) = l.escrito
        ? (est.alertaFondo, est.alertaTexto)
        : (est.tardeFondo, est.tardeTexto);
    return Card(
      child: ListTile(
        onTap: alTocar,
        leading: Icon(
          l.escrito ? Icons.description_outlined : Icons.record_voice_over,
        ),
        title: Text(guardia ?? fechaCorta(l.fecha)),
        subtitle: Text(
          guardia == null ? l.motivo : '${fechaCorta(l.fecha)} · ${l.motivo}',
        ),
        trailing: Chip(
          label: Text(
            nombreTipoLlamado(l.tipo),
            style: TextStyle(color: texto),
          ),
          backgroundColor: fondo,
          side: BorderSide.none,
          visualDensity: VisualDensity.compact,
        ),
      ),
    );
  }
}
