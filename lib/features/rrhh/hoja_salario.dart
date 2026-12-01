// lib/features/rrhh/hoja_salario.dart
// Hoja inferior para fijar el salario diario de un guardia (fijar_salario,
// SOLO rrhh) con su historial. Devuelve true si se fijó un salario.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../monitoreo/comunes.dart';
import 'planilla_service.dart';

Future<bool?> abrirHojaSalario(
  BuildContext context, {
  required String guardiaId,
  required String nombre,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, scroll) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: _HojaSalario(
          guardiaId: guardiaId,
          nombre: nombre,
          scroll: scroll,
        ),
      ),
    ),
  );
}

class _HojaSalario extends StatefulWidget {
  final String guardiaId;
  final String nombre;
  final ScrollController scroll;

  const _HojaSalario({
    required this.guardiaId,
    required this.nombre,
    required this.scroll,
  });

  @override
  State<_HojaSalario> createState() => _HojaSalarioState();
}

class _HojaSalarioState extends State<_HojaSalario> {
  final _servicio = const PlanillaService();
  final _salario = TextEditingController();

  List<SalarioGuardia>? _historial;
  String? _errorHistorial;
  String? _vigenteDesde; // null = el servidor decide (por defecto)
  String? _errorSalario;
  bool _enviando = false;
  String? _errorEnvio;

  @override
  void initState() {
    super.initState();
    _cargarHistorial();
  }

  @override
  void dispose() {
    _salario.dispose();
    super.dispose();
  }

  Future<void> _cargarHistorial() async {
    setState(() => _errorHistorial = null);
    try {
      final h = await _servicio.historialSalarios(widget.guardiaId);
      if (mounted) setState(() => _historial = h);
    } catch (e) {
      if (mounted) setState(() => _errorHistorial = mensajeDeError(e));
    }
  }

  Future<void> _elegirFecha() async {
    final hoy = DateTime.parse(hoyHonduras());
    final f = await showDatePicker(
      context: context,
      initialDate: _vigenteDesde == null ? hoy : DateTime.parse(_vigenteDesde!),
      firstDate: hoy.subtract(const Duration(days: 365)),
      lastDate: hoy.add(const Duration(days: 365)),
      helpText: 'Vigente desde',
    );
    if (f != null && mounted) setState(() => _vigenteDesde = textoDeFecha(f));
  }

  Future<void> _guardar() async {
    final error = validarSalario(_salario.text);
    setState(() {
      _errorSalario = error;
      _errorEnvio = null;
    });
    if (error != null) return;
    final valor = leerSalario(_salario.text)!;
    final desde = _vigenteDesde == null
        ? 'la fecha que asigne el servidor (por defecto)'
        : 'el ${fechaCorta(_vigenteDesde!)}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Fijar salario'),
        content: Text(
          'Salario diario de ${widget.nombre}: ${formatoLempiras(valor)}, '
          'vigente desde $desde.\n\n¿Confirmar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _enviando = true);
    try {
      await _servicio.fijarSalario(
        guardiaId: widget.guardiaId,
        salario: valor,
        vigenteDesde: _vigenteDesde,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _errorEnvio = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final historial = _historial;
    final vigente = historial == null
        ? null
        : salarioVigente(historial, hoyHonduras());
    return ListView(
      controller: widget.scroll,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Text(widget.nombre, style: tema.textTheme.titleLarge),
        Text(
          vigente == null
              ? 'Sin salario vigente hoy'
              : 'Vigente hoy: ${formatoLempiras(vigente.salarioDiario)} '
                    '(desde ${fechaCorta(vigente.vigenteDesde)})',
          style: TextStyle(
            color: vigente == null ? tema.colorScheme.error : null,
          ),
        ),
        const SizedBox(height: 16),
        Text('Nuevo salario diario', style: tema.textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(
          controller: _salario,
          enabled: !_enviando,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          decoration: InputDecoration(
            prefixText: 'L ',
            labelText: 'Salario diario (mayor que 0 y menor que 100,000)',
            errorText: _errorSalario,
            border: const OutlineInputBorder(),
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event),
          title: const Text('Vigente desde (opcional)'),
          subtitle: Text(
            _vigenteDesde == null
                ? 'Sin elegir: el servidor usa su valor por defecto'
                : fechaCorta(_vigenteDesde!),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_vigenteDesde != null)
                IconButton(
                  tooltip: 'Quitar fecha',
                  onPressed: _enviando
                      ? null
                      : () => setState(() => _vigenteDesde = null),
                  icon: const Icon(Icons.clear),
                ),
              TextButton(
                onPressed: _enviando ? null : _elegirFecha,
                child: const Text('Elegir'),
              ),
            ],
          ),
        ),
        if (_errorEnvio != null) CajaError(_errorEnvio!),
        if (_enviando) const LinearProgressIndicator(),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _enviando ? null : _guardar,
          child: const Text('Fijar salario'),
        ),
        const SizedBox(height: 24),
        Text('Historial', style: tema.textTheme.titleMedium),
        const SizedBox(height: 4),
        if (_errorHistorial != null)
          CajaError(_errorHistorial!, alReintentar: _cargarHistorial)
        else if (historial == null)
          const LinearProgressIndicator()
        else if (historial.isEmpty)
          const Text('Sin salarios registrados.')
        else
          for (final s in historial)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                identical(s, vigente) ? Icons.check_circle : Icons.history,
                color: identical(s, vigente) ? tema.colorScheme.primary : null,
              ),
              title: Text(formatoLempiras(s.salarioDiario)),
              subtitle: Text(
                'Desde ${fechaCorta(s.vigenteDesde)}'
                '${identical(s, vigente) ? ' · vigente' : ''}'
                '${s.vigenteDesde.compareTo(hoyHonduras()) > 0 ? ' · futuro' : ''}',
              ),
            ),
      ],
    );
  }
}
