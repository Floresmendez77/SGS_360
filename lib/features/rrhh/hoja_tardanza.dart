// lib/features/rrhh/hoja_tardanza.dart
// Hoja inferior de una tardanza: resumen de reincidencia del guardia
// (30 y 90 días), resumen de llamados de atención y acciones:
// - Menos de 30 min: solo "Registrar llamado de atención" (con
//   p_asistencia_id; el servidor la resuelve sin descuento).
// - 30 min o más: Compensada / No compensada (resolver_tardanza) y, además,
//   el llamado opcional.
// Al resolver con éxito se cierra devolviendo el texto del resultado.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../llamados/llamados_service.dart';
import '../llamados/llamados_widgets.dart';
import '../monitoreo/comunes.dart';
import '../monitoreo/detalle_visita_page.dart' show MiniaturaEvidencia;
import 'dialogo_motivo.dart';
import 'impacto_pago.dart';
import 'planilla_service.dart' show CausaDescuento;
import 'rrhh_service.dart';

const ayudaCompensacion =
    'Regla: si llegó tarde pero se quedó el mismo tiempo después de su hora '
    'de salida = COMPENSADA. Si salió antes (o a su hora) = NO COMPENSADA.';

const ayudaMenosDe30 =
    'Una tardanza de menos de $minutosMinimoDescuento minutos no descuenta '
    'el día: se registra un llamado de atención.';

/// Abre la hoja. Devuelve el texto del resultado si se resolvió.
Future<String?> abrirHojaTardanza(BuildContext context, AsistenciaRrhh a) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, scroll) =>
          _HojaTardanza(asistencia: a, scroll: scroll),
    ),
  );
}

class _HojaTardanza extends StatefulWidget {
  final AsistenciaRrhh asistencia;
  final ScrollController scroll;

  const _HojaTardanza({required this.asistencia, required this.scroll});

  @override
  State<_HojaTardanza> createState() => _HojaTardanzaState();
}

class _HojaTardanzaState extends State<_HojaTardanza> {
  final _servicio = const RrhhService();
  final _llamadosServicio = const LlamadosService();

  ResumenReincidencia? _resumen;
  String? _errorResumen;
  ResumenLlamados? _llamados;
  String? _errorLlamados;
  bool _enviando = false;
  String? _errorEnvio;

  @override
  void initState() {
    super.initState();
    _cargarResumen();
    _cargarLlamados();
  }

  Future<void> _cargarLlamados() async {
    setState(() => _errorLlamados = null);
    try {
      final r = await _llamadosServicio.resumen(widget.asistencia.guardiaId);
      if (mounted) setState(() => _llamados = r);
    } catch (e) {
      if (mounted) setState(() => _errorLlamados = mensajeDeError(e));
    }
  }

  Future<void> _registrarLlamado() async {
    final a = widget.asistencia;
    final acciones = accionesTardanza(a.minutosTarde);
    // Con 30 min o más y la tardanza pendiente, NO se manda la asistencia:
    // el servidor la resolvería sin descuento y saltaría la decisión de
    // Compensada / No compensada.
    final enlazar = acciones.soloLlamado || !a.tardanzaPendiente;
    setState(() {
      _enviando = true;
      _errorEnvio = null;
    });
    try {
      final tipo = await registrarLlamadoConDialogo(
        context,
        guardiaId: a.guardiaId,
        guardiaNombre: a.guardia,
        asistenciaId: enlazar ? a.id : null,
        detalle:
            'Tardanza del ${fechaCorta(a.fecha)} (${a.minutosTarde} min).'
            '${acciones.soloLlamado ? '\nLa tardanza queda resuelta sin descuento.' : ''}',
        resumen: _llamados,
      );
      if (tipo == null || !mounted) return;
      if (acciones.soloLlamado) {
        Navigator.of(context).pop(mensajeLlamadoRegistrado(tipo));
      } else {
        await _cargarLlamados();
      }
    } catch (e) {
      if (mounted) setState(() => _errorEnvio = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _cargarResumen() async {
    setState(() => _errorResumen = null);
    try {
      final r = await _servicio.reincidencia(widget.asistencia.guardiaId);
      if (mounted) setState(() => _resumen = r);
    } catch (e) {
      if (mounted) setState(() => _errorResumen = mensajeDeError(e));
    }
  }

  Future<void> _resolver(bool compensada) async {
    final a = widget.asistencia;
    final etiqueta = compensada ? 'COMPENSADA' : 'NO COMPENSADA';
    final motivo = await pedirMotivoYConfirmar(
      context,
      titulo: compensada ? 'Compensada' : 'No compensada',
      resumen:
          'Vas a marcar la tardanza de ${a.guardia} del '
          '${fechaCorta(a.fecha)} (${a.minutosTarde} min) como $etiqueta.',
      ayuda: ayudaCompensacion,
      textoBoton: 'Confirmar',
    );
    if (motivo == null || !mounted) return;
    setState(() {
      _enviando = true;
      _errorEnvio = null;
    });
    try {
      await _servicio.resolverTardanza(
        asistenciaId: a.id,
        compensada: compensada,
        motivo: motivo,
      );
      if (mounted) {
        Navigator.of(context)
            .pop('Tardanza de ${a.guardia} marcada como $etiqueta.');
      }
    } catch (e) {
      if (mounted) setState(() => _errorEnvio = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.asistencia;
    final tema = Theme.of(context);
    final acciones = accionesTardanza(a.minutosTarde);
    return ListView(
      controller: widget.scroll,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (a.fotoRuta != null) ...[
              MiniaturaEvidencia(ruta: a.fotoRuta!, titulo: a.guardia),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(a.guardia, style: tema.textTheme.titleLarge),
                  Text(a.puesto),
                  Text(
                    '${fechaCorta(a.fecha)} · ${a.minutosTarde} min tarde'
                    '${a.horaLlegada == null ? '' : ' · llegó ${a.horaLlegada}'}',
                  ),
                  Text('Estado actual: ${a.resultadoTardanza}'),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _reincidencia(context),
        const SizedBox(height: 8),
        ResumenLlamadosCard(
          resumen: _llamados,
          error: _errorLlamados,
          alReintentar: _cargarLlamados,
        ),
        const SizedBox(height: 8),
        Card(
          color: tema.colorScheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              acciones.soloLlamado ? ayudaMenosDe30 : ayudaCompensacion,
              style: TextStyle(color: tema.colorScheme.onSecondaryContainer),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (acciones.resolver) ...[
          ImpactoPagoCard(asistencia: a, causa: CausaDescuento.tardanza),
          const SizedBox(height: 12),
        ],
        if (_errorEnvio != null) CajaError(_errorEnvio!),
        if (_enviando) const LinearProgressIndicator(),
        const SizedBox(height: 8),
        if (acciones.soloLlamado)
          FilledButton.icon(
            onPressed: _enviando ? null : _registrarLlamado,
            icon: const Icon(Icons.record_voice_over),
            label: const Text('Registrar llamado de atención'),
          ),
        if (acciones.resolver) ...[
          _botonesResolver(context),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _enviando ? null : _registrarLlamado,
            icon: const Icon(Icons.record_voice_over),
            label: const Text('Registrar llamado de atención (opcional)'),
          ),
        ],
      ],
    );
  }

  Widget _botonesResolver(BuildContext context) {
    final tema = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: FilledButton(
            onPressed: _enviando ? null : () => _resolver(true),
            child: const Text('Compensada'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: tema.colorScheme.error,
              foregroundColor: tema.colorScheme.onError,
            ),
            onPressed: _enviando ? null : () => _resolver(false),
            child: const Text('No compensada'),
          ),
        ),
      ],
    );
  }

  Widget _reincidencia(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    if (_errorResumen != null) {
      return CajaError(_errorResumen!, alReintentar: _cargarResumen);
    }
    final r = _resumen;
    if (r == null) return const LinearProgressIndicator();
    final rojo = r.reincidente;
    return Card(
      color: rojo ? esquema.errorContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Reincidencia',
                    style: tema.textTheme.titleMedium?.copyWith(
                      color: rojo ? esquema.onErrorContainer : null,
                    ),
                  ),
                ),
                if (rojo)
                  Chip(
                    avatar: Icon(Icons.warning_amber, color: esquema.onError),
                    label: Text(
                      'Reincidente',
                      style: TextStyle(
                        color: esquema.onError,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    backgroundColor: esquema.error,
                    side: BorderSide.none,
                  ),
              ],
            ),
            Text(
              'Tardanzas en los últimos 30 días: ${r.en30}\n'
              'Tardanzas en los últimos 90 días: ${r.en90}',
              style: TextStyle(color: rojo ? esquema.onErrorContainer : null),
            ),
            const SizedBox(height: 8),
            if (r.fechas.isEmpty) const Text('Sin tardanzas en 90 días.'),
            for (final t in r.fechas)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    SizedBox(width: 96, child: Text(fechaCorta(t.fecha))),
                    SizedBox(width: 64, child: Text('${t.minutos} min')),
                    Expanded(
                      child: Text(switch (t.compensada) {
                        null => 'Pendiente',
                        true => 'Compensada',
                        false => 'No compensada',
                      }),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
