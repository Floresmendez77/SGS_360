// lib/features/reportes/nuevo_reporte_page.dart
// "Nuevo reporte" del jefe regional: puesto (de su región), tipo (Novedad,
// Incidente, Observación) y texto de 5 a 1000 caracteres con contador.
// Si hay una ronda en curso, el reporte se enlaza a ella por defecto (con
// una casilla para quitarlo); el servidor exige que sea del mismo puesto.
// Desde "Ronda en curso" se abre con el puesto y la ronda ya elegidos.
// Al guardar cierra devolviendo true.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/tema.dart';
import '../guardias/guardias_service.dart' show Puesto;
import '../monitoreo/comunes.dart';
import '../rondas/rondas_service.dart';
import 'reportes_service.dart';

class NuevoReportePage extends StatefulWidget {
  final String? regionId;

  /// Puesto ya elegido (desde la ronda en curso). No se puede cambiar.
  final Puesto? puestoFijo;

  /// Ronda ya elegida (desde la ronda en curso).
  final String? rondaId;

  const NuevoReportePage({
    super.key,
    required this.regionId,
    this.puestoFijo,
    this.rondaId,
  });

  @override
  State<NuevoReportePage> createState() => _NuevoReportePageState();
}

class _NuevoReportePageState extends State<NuevoReportePage> {
  final _servicio = const ReportesService();
  final _texto = TextEditingController();

  List<Puesto> _puestos = [];
  bool _cargando = true;
  String? _errorCarga;

  // Ronda en curso: la recibida o la que se encuentre al abrir.
  String? _rondaId;
  String? _rondaPuestoId;
  String? _rondaPuestoNombre;
  bool _enlazar = true;

  String? _puestoId;
  String _tipo = 'novedad';
  String? _errorTexto;
  String? _errorEnvio;
  bool _enviando = false;

  bool get _fijo => widget.puestoFijo != null;

  @override
  void initState() {
    super.initState();
    _texto.addListener(() => setState(() {}));
    final fijo = widget.puestoFijo;
    if (fijo != null) {
      _puestoId = fijo.id;
      _puestos = [fijo];
      _rondaId = widget.rondaId;
      _rondaPuestoId = widget.rondaId == null ? null : fijo.id;
      _rondaPuestoNombre = fijo.nombre;
      _cargando = false;
    } else {
      _cargar();
    }
  }

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _errorCarga = null;
    });
    try {
      final r = await Future.wait<Object?>([
        _servicio.puestosDeRegion(widget.regionId),
        const RondasService().rondaEnCurso().catchError((_) => null),
      ]);
      if (!mounted) return;
      final ronda = r[1] as ParadaRonda?;
      setState(() {
        _puestos = r[0] as List<Puesto>;
        if (ronda != null) {
          _rondaId = ronda.rondaId;
          _rondaPuestoId = ronda.puestoId;
          _rondaPuestoNombre = ronda.puestoNombre;
          // Por defecto, el puesto de la ronda en curso.
          if (_puestos.any((p) => p.id == ronda.puestoId)) {
            _puestoId = ronda.puestoId;
          } else {
            _puestos = [
              Puesto(ronda.puestoId, ronda.puestoNombre),
              ..._puestos,
            ];
            _puestoId = ronda.puestoId;
          }
        }
      });
    } catch (e) {
      if (mounted) setState(() => _errorCarga = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  /// La ronda en curso solo se puede enlazar si es del puesto elegido.
  bool get _rondaAplica =>
      _rondaId != null && _rondaPuestoId != null && _rondaPuestoId == _puestoId;

  Future<void> _guardar() async {
    setState(() {
      _errorTexto = validarTextoReporte(_texto.text);
      _errorEnvio = _puestoId == null ? 'Elige un puesto.' : null;
    });
    if (_errorTexto != null || _errorEnvio != null) return;
    setState(() => _enviando = true);
    try {
      await _servicio.crear(
        puestoId: _puestoId!,
        texto: _texto.text,
        tipo: _tipo,
        rondaId: _rondaAplica && _enlazar ? _rondaId : null,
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
    final est = context.estados;
    final contador = contadorCaracteres(_texto.text);
    return Scaffold(
      appBar: AppBar(title: Text(_fijo ? 'Reportar novedad' : 'Nuevo reporte')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_cargando) const LinearProgressIndicator(),
          if (_errorCarga != null)
            CajaError(_errorCarga!, alReintentar: _cargar),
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
            onChanged: _fijo || _enviando
                ? null
                : (v) => setState(() => _puestoId = v),
          ),
          const SizedBox(height: 16),
          Text('Tipo', style: tema.textTheme.titleSmall),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              segments: [
                for (final t in tiposReporte)
                  ButtonSegment(value: t, label: Text(nombreTipoReporte(t))),
              ],
              selected: {_tipo},
              onSelectionChanged: _enviando
                  ? null
                  : (s) => setState(() => _tipo = s.first),
            ),
          ),
          if (_tipo == 'incidente')
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Un incidente avisa a Monitoreo con una alerta.',
                style: TextStyle(color: est.alerta),
              ),
            ),
          const SizedBox(height: 16),
          TextField(
            controller: _texto,
            enabled: !_enviando,
            minLines: 4,
            maxLines: 10,
            maxLength: maxCaracteresReporte,
            textCapitalization: TextCapitalization.sentences,
            buildCounter:
                (_, {required currentLength, required isFocused, maxLength}) =>
                    Text(
                      contador.texto,
                      style: TextStyle(
                        color: contador.valido ? est.neutro : est.alerta,
                      ),
                    ),
            decoration: InputDecoration(
              labelText: 'Qué pasó',
              helperText: 'Mínimo $minCaracteresReporte caracteres.',
              errorText: _errorTexto,
              border: const OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
          ),
          if (_rondaId != null) ...[
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _rondaAplica && _enlazar,
              onChanged: !_rondaAplica || _enviando
                  ? null
                  : (v) => setState(() => _enlazar = v ?? false),
              title: const Text('Enlazar a la ronda en curso'),
              subtitle: Text(
                _rondaAplica
                    ? 'Ronda en ${_rondaPuestoNombre ?? 'este puesto'}'
                    : 'La ronda en curso es de ${_rondaPuestoNombre ?? 'otro puesto'}; '
                          'este reporte no se enlazará.',
              ),
            ),
          ],
          const SizedBox(height: 8),
          if (_errorEnvio != null) CajaError(_errorEnvio!),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton.icon(
            onPressed: _enviando || _cargando ? null : _guardar,
            icon: _enviando
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send),
            label: const Text('Enviar reporte'),
          ),
        ),
      ),
    );
  }
}
