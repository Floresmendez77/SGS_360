// lib/features/rrhh/detalle_asistencia_page.dart
// Detalle de una asistencia con foto y acciones de RRHH:
// - Corregir estado (corregir_asistencia) con motivo y, si es tardó, minutos.
// - Marcar / quitar "Salió antes de tiempo" (marcar_salida_anticipada).
// Al cerrar devuelve true si hubo algún cambio.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/responsivo.dart';
import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../auth/boton_salir.dart';
import '../monitoreo/comunes.dart';
import '../monitoreo/detalle_visita_page.dart' show MiniaturaEvidencia;
import 'dialogo_motivo.dart';
import 'impacto_pago.dart';
import 'planilla_service.dart' show CausaDescuento;
import 'rrhh_service.dart';

class DetalleAsistenciaPage extends StatefulWidget {
  final AsistenciaRrhh asistencia;

  const DetalleAsistenciaPage({super.key, required this.asistencia});

  @override
  State<DetalleAsistenciaPage> createState() => _DetalleAsistenciaPageState();
}

class _DetalleAsistenciaPageState extends State<DetalleAsistenciaPage> {
  final _servicio = const RrhhService();

  late AsistenciaRrhh _a = widget.asistencia;
  bool _cambio = false;
  bool _enviando = false;
  String? _error;

  /// Ejecuta una acción, relee la asistencia y muestra el resultado.
  Future<void> _ejecutar(
    Future<void> Function() accion,
    String Function(AsistenciaRrhh nueva) textoResultado,
  ) async {
    setState(() {
      _enviando = true;
      _error = null;
    });
    try {
      await accion();
      _cambio = true;
      final nueva = await _servicio.asistencia(_a.id);
      if (!mounted) return;
      setState(() => _a = nueva);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(textoResultado(nueva))));
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _corregir() async {
    final r = await showDialog<_Correccion>(
      context: context,
      builder: (_) => _DialogoCorregir(actual: _a),
    );
    if (r == null || !mounted) return;
    await _ejecutar(
      () => _servicio.corregirAsistencia(
        asistenciaId: _a.id,
        estadoNuevo: r.estado,
        motivo: r.motivo,
        minutosTarde: r.minutos,
      ),
      (n) => 'Asistencia corregida: ${n.estadoTexto}.',
    );
  }

  Future<void> _salidaAnticipada() async {
    final valor = !_a.salidaAnticipada;
    final motivo = await pedirMotivoYConfirmar(
      context,
      titulo: valor ? 'Salió antes de tiempo' : 'Quitar salida anticipada',
      resumen: valor
          ? 'Vas a marcar que ${_a.guardia} salió antes de tiempo el '
                '${fechaCorta(_a.fecha)}.'
          : 'Vas a quitar la marca de salida anticipada de ${_a.guardia} '
                'del ${fechaCorta(_a.fecha)}.',
      textoBoton: 'Confirmar',
      extra: valor
          ? ImpactoPagoCard(
              asistencia: _a,
              causa: CausaDescuento.salidaAnticipada,
            )
          : null,
    );
    if (motivo == null || !mounted) return;
    await _ejecutar(
      () => _servicio.marcarSalidaAnticipada(
        asistenciaId: _a.id,
        valor: valor,
        motivo: motivo,
      ),
      (n) => n.salidaAnticipada
          ? 'Marcado: salió antes de tiempo.'
          : 'Se quitó la marca de salida anticipada.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final a = _a;
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_cambio);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Asistencia'),
          actions: const [BotonSalir()],
        ),
        body: AnchoFormulario(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (a.fotoRuta != null)
                    MiniaturaEvidencia(ruta: a.fotoRuta!, titulo: a.guardia)
                  else
                    const SizedBox(
                      width: 64,
                      height: 64,
                      child: Icon(Icons.no_photography_outlined),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a.guardia, style: tema.textTheme.titleLarge),
                        Text(a.puesto),
                        if (a.fotoRuta != null)
                          Text(
                            'Toca la foto para ampliarla.',
                            style: tema.textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _fila('Fecha', fechaCorta(a.fecha)),
                      _fila('Estado', a.estadoTexto),
                      _fila('Hora de llegada', a.horaLlegada ?? '—'),
                      if (a.motivoAusencia != null)
                        _fila('Motivo ausencia', a.motivoAusencia!),
                      _fila(
                        'Carnet',
                        a.sinCarnet ? 'Sin carnet' : 'Con carnet',
                      ),
                      _fila(
                        'Salida antes',
                        a.salidaAnticipada ? 'Sí, salió antes' : 'No',
                      ),
                      if (a.esTardanza) _fila('Tardanza', a.resultadoTardanza),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (_error != null) CajaError(_error!),
              if (_enviando) const LinearProgressIndicator(),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _enviando ? null : _corregir,
                icon: const Icon(Icons.edit),
                label: const Text('Corregir estado'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _enviando ? null : _salidaAnticipada,
                icon: Icon(
                  a.salidaAnticipada ? Icons.undo : Icons.directions_walk,
                ),
                label: Text(
                  a.salidaAnticipada
                      ? 'Quitar "Salió antes de tiempo"'
                      : 'Marcar "Salió antes de tiempo"',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fila(String etiqueta, String valor) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 130, child: Text(etiqueta)),
        Expanded(
          child: Text(
            valor,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

typedef _Correccion = ({String estado, int? minutos, String motivo});

class _DialogoCorregir extends StatefulWidget {
  final AsistenciaRrhh actual;

  const _DialogoCorregir({required this.actual});

  @override
  State<_DialogoCorregir> createState() => _DialogoCorregirState();
}

class _DialogoCorregirState extends State<_DialogoCorregir> {
  late String _estado = widget.actual.estado;
  late final _minutos = TextEditingController(
    text: widget.actual.esTardanza ? '${widget.actual.minutosTarde}' : '',
  );
  final _motivo = TextEditingController();
  String? _errorMinutos;
  String? _errorMotivo;

  @override
  void dispose() {
    _minutos.dispose();
    _motivo.dispose();
    super.dispose();
  }

  void _confirmar() {
    final esTarde = _estado == 'tardo';
    setState(() {
      _errorMinutos = esTarde ? validarMinutosTarde(_minutos.text) : null;
      _errorMotivo = validarMotivo(_motivo.text);
    });
    if (_errorMinutos != null || _errorMotivo != null) return;
    Navigator.of(context).pop((
      estado: _estado,
      minutos: esTarde ? int.parse(_minutos.text.trim()) : null,
      motivo: _motivo.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.actual;
    return AlertDialog(
      title: const Text('Corregir estado'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${a.guardia} · ${fechaCorta(a.fecha)}\n'
              'Estado actual: ${a.estadoTexto}',
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: [
                for (final e in estadosAsistencia)
                  ButtonSegment(
                    value: e,
                    label: Text(nombreEstadoAsistencia(e)),
                  ),
              ],
              selected: {_estado},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _estado = s.first),
            ),
            if (_estado == 'tardo') ...[
              const SizedBox(height: 12),
              TextField(
                controller: _minutos,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: 'Minutos de tardanza',
                  errorText: _errorMinutos,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
            if (_estado == 'no_asistio') ...[
              const SizedBox(height: 12),
              ImpactoPagoCard(asistencia: a, causa: CausaDescuento.ausencia),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _motivo,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Motivo (mínimo $minLetrasMotivo letras)',
                errorText: _errorMotivo,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _confirmar,
          child: const Text('Confirmar corrección'),
        ),
      ],
    );
  }
}
