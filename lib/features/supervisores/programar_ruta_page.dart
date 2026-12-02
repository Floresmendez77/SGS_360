// lib/features/supervisores/programar_ruta_page.dart
// Formulario "Programar ruta": supervisor, puesto, fecha (hoy a 30 días
// adelante), orden y hora esperada (opcional) → programar_ruta.
// Crea o actualiza la parada. Al guardar cierra devolviendo la fecha.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../guardias/guardias_service.dart' show GuardiasService, Puesto;
import '../monitoreo/comunes.dart';
import 'supervisores_service.dart';

class ProgramarRutaPage extends StatefulWidget {
  /// Hoy en Honduras (hoyHonduras()).
  final String hoy;

  const ProgramarRutaPage({super.key, required this.hoy});

  @override
  State<ProgramarRutaPage> createState() => _ProgramarRutaPageState();
}

class _ProgramarRutaPageState extends State<ProgramarRutaPage> {
  final _servicio = const SupervisoresService();
  final _orden = TextEditingController(text: '1');

  List<SupervisorOpcion> _supervisores = [];
  List<Puesto> _puestos = [];
  bool _cargando = true;
  String? _errorCarga;

  String? _supervisorId;
  String? _puestoId;
  late String _fecha = widget.hoy;
  String? _hora; // "HH:mm"
  String? _errorOrden;
  String? _errorEnvio;
  bool _enviando = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _orden.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _errorCarga = null;
    });
    try {
      final r = await Future.wait([
        _servicio.supervisoresActivos(),
        const GuardiasService().puestosActivos(),
      ]);
      if (!mounted) return;
      setState(() {
        _supervisores = r[0] as List<SupervisorOpcion>;
        _puestos = r[1] as List<Puesto>;
      });
    } catch (e) {
      if (mounted) setState(() => _errorCarga = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _elegirFecha() async {
    final hoy = DateTime.parse(widget.hoy);
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(_fecha),
      firstDate: hoy,
      lastDate: hoy.add(const Duration(days: maxDiasProgramarRuta)),
      helpText: 'Fecha de la ruta (hasta $maxDiasProgramarRuta días)',
    );
    if (d != null && mounted) setState(() => _fecha = textoDeFecha(d));
  }

  Future<void> _elegirHora() async {
    final inicial = _hora == null
        ? const TimeOfDay(hour: 7, minute: 0)
        : TimeOfDay(
            hour: minutosDelDia(_hora!) ~/ 60,
            minute: minutosDelDia(_hora!) % 60,
          );
    final t = await showTimePicker(
      context: context,
      initialTime: inicial,
      helpText: 'Hora esperada de llegada',
    );
    if (t == null || !mounted) return;
    setState(() {
      _hora =
          '${t.hour.toString().padLeft(2, '0')}:'
          '${t.minute.toString().padLeft(2, '0')}';
    });
  }

  Future<void> _guardar() async {
    final errorFecha = validarFechaRuta(_fecha, widget.hoy);
    setState(() {
      _errorOrden = validarOrden(_orden.text);
      _errorEnvio = _supervisorId == null
          ? 'Elige un supervisor.'
          : _puestoId == null
          ? 'Elige un puesto.'
          : errorFecha;
    });
    if (_errorOrden != null || _errorEnvio != null) return;
    setState(() => _enviando = true);
    try {
      await _servicio.programarRuta(
        supervisorId: _supervisorId!,
        fecha: _fecha,
        puestoId: _puestoId!,
        orden: int.parse(_orden.text.trim()),
        horaEsperada: _hora,
      );
      if (mounted) Navigator.of(context).pop(_fecha);
    } catch (e) {
      if (mounted) setState(() => _errorEnvio = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Programar ruta')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_cargando) const LinearProgressIndicator(),
          if (_errorCarga != null)
            CajaError(_errorCarga!, alReintentar: _cargar),
          if (!_cargando && _errorCarga == null && _supervisores.isEmpty)
            const AvisosDatos([
              'El servidor no devolvió supervisores activos. Puede faltar un '
                  'permiso de lectura (RLS) en "usuarios" para este rol.',
            ]),
          DropdownButtonFormField<String>(
            initialValue: _supervisorId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Supervisor',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final s in _supervisores)
                DropdownMenuItem(value: s.id, child: Text(s.etiqueta)),
            ],
            onChanged: _enviando
                ? null
                : (v) => setState(() => _supervisorId = v),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _puestoId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Puesto',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final p in _puestos)
                DropdownMenuItem(value: p.id, child: Text(p.nombre)),
            ],
            onChanged: _enviando ? null : (v) => setState(() => _puestoId = v),
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: const Text('Fecha'),
            subtitle: Text(fechaCorta(_fecha)),
            trailing: TextButton(
              onPressed: _enviando ? null : _elegirFecha,
              child: const Text('Cambiar'),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.schedule),
            title: const Text('Hora esperada (opcional)'),
            subtitle: Text(_hora ?? 'Sin hora'),
            trailing: Wrap(
              children: [
                if (_hora != null)
                  IconButton(
                    tooltip: 'Quitar hora',
                    onPressed: _enviando
                        ? null
                        : () => setState(() => _hora = null),
                    icon: const Icon(Icons.clear),
                  ),
                TextButton(
                  onPressed: _enviando ? null : _elegirHora,
                  child: const Text('Elegir'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _orden,
            enabled: !_enviando,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(3),
            ],
            decoration: InputDecoration(
              labelText: 'Orden en la ruta',
              errorText: _errorOrden,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Si la parada ya existe, el servidor la actualiza.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          if (_errorEnvio != null) CajaError(_errorEnvio!),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            onPressed: _enviando || _cargando ? null : _guardar,
            child: _enviando
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Guardar parada'),
          ),
        ),
      ),
    );
  }
}
