// lib/features/rrhh/falta_manual_page.dart
// "Registrar falta manual": fecha (máximo 45 días atrás), guardia con
// asignación vigente en esa fecha y motivo → registrar_falta_manual.
// Al registrar con éxito cierra devolviendo true.
// Desde "Faltistas" se abre con la fecha y el guardia ya llenos.
import 'package:material_ui/material_ui.dart';

import '../../core/responsivo.dart';
import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../monitoreo/comunes.dart';
import 'rrhh_service.dart';

class FaltaManualPage extends StatefulWidget {
  /// Fecha "yyyy-MM-dd" inicial; si es nula, hoy en Honduras.
  final String? fechaInicial;

  /// Guardia (y puesto) a dejar elegido al cargar, si tiene asignación.
  final String? guardiaIdInicial;
  final String? puestoIdInicial;

  const FaltaManualPage({
    super.key,
    this.fechaInicial,
    this.guardiaIdInicial,
    this.puestoIdInicial,
  });

  @override
  State<FaltaManualPage> createState() => _FaltaManualPageState();
}

class _FaltaManualPageState extends State<FaltaManualPage> {
  final _servicio = const RrhhService();
  final _motivo = TextEditingController();
  final _busqueda = TextEditingController();

  late final String _hoy = hoyHonduras();
  late String _fecha = widget.fechaInicial ?? _hoy;
  late String? _guardiaPorElegir = widget.guardiaIdInicial;
  List<AsignacionVigente> _asignaciones = [];
  List<String> _avisos = [];
  AsignacionVigente? _elegida;
  bool _cargando = true;
  String? _errorCarga;
  String? _errorMotivo;
  bool _enviando = false;
  String? _errorEnvio;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _motivo.dispose();
    _busqueda.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _errorCarga = null;
      _elegida = null;
    });
    try {
      final r = await _servicio.asignacionesVigentes(_fecha);
      if (!mounted) return;
      setState(() {
        _asignaciones = r.datos;
        _avisos = r.avisos;
        final g = _guardiaPorElegir;
        if (g != null) {
          _guardiaPorElegir = null; // solo en la primera carga
          _elegida = asignacionDelGuardia(
            r.datos,
            g,
            puestoId: widget.puestoIdInicial,
          );
          if (_elegida != null) {
            _busqueda.text = _elegida!.guardia;
          } else {
            _avisos = [
              ..._avisos,
              'El guardia no tiene asignación vigente en esa fecha. '
                  'Elígelo de la lista si corresponde.',
            ];
          }
        }
      });
    } catch (e) {
      if (mounted) setState(() => _errorCarga = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _elegirFecha() async {
    final hoy = DateTime.parse(_hoy);
    final elegida = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(_fecha),
      firstDate: hoy.subtract(const Duration(days: maxDiasFaltaManual)),
      lastDate: hoy,
      helpText: 'Fecha de la falta (máx. $maxDiasFaltaManual días atrás)',
    );
    if (elegida == null || !mounted) return;
    setState(() => _fecha = textoDeFecha(elegida));
    await _cargar();
  }

  Future<void> _registrar() async {
    final a = _elegida;
    final errorFecha = validarFechaFalta(_fecha, _hoy);
    setState(() {
      _errorMotivo = validarMotivo(_motivo.text);
      _errorEnvio = errorFecha ?? (a == null ? 'Elige un guardia.' : null);
    });
    if (a == null || _errorMotivo != null || _errorEnvio != null) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Registrar falta manual'),
        content: Text(
          'Vas a registrar una FALTA de ${a.guardia} en ${a.puesto} '
          'el ${fechaCorta(_fecha)}.\n\nMotivo: ${_motivo.text.trim()}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Registrar falta'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _enviando = true);
    try {
      await _servicio.registrarFaltaManual(
        asignacionId: a.id,
        fecha: _fecha,
        motivo: _motivo.text,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.check_circle),
          title: const Text('Falta registrada'),
          content: Text(
            'Se registró la falta de ${a.guardia} del ${fechaCorta(_fecha)}.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Aceptar'),
            ),
          ],
        ),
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
    final visibles = _asignaciones
        .where((a) => coincideNombre(a.guardia, _busqueda.text))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Registrar falta manual')),
      body: AnchoFormulario(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: const Text('Fecha de la falta'),
              subtitle: Text(fechaCorta(_fecha)),
              trailing: TextButton(
                onPressed: _enviando ? null : _elegirFecha,
                child: const Text('Cambiar'),
              ),
            ),
            const SizedBox(height: 8),
            Text('Guardia', style: tema.textTheme.titleMedium),
            const SizedBox(height: 4),
            TextField(
              controller: _busqueda,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Buscar guardia por nombre',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            if (_cargando) const LinearProgressIndicator(),
            if (_errorCarga != null)
              CajaError(_errorCarga!, alReintentar: _cargar),
            AvisosDatos(_avisos),
            if (!_cargando && _errorCarga == null && visibles.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'No hay guardias con asignación vigente en esa fecha.',
                ),
              ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final a in visibles)
                    ListTile(
                      selected: _elegida?.id == a.id,
                      selectedTileColor: tema.colorScheme.primaryContainer,
                      leading: Icon(
                        _elegida?.id == a.id
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                      ),
                      title: Text(a.guardia),
                      subtitle: Text('${a.puesto} · Turno ${a.turno}'),
                      onTap: _enviando
                          ? null
                          : () => setState(() => _elegida = a),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _motivo,
              enabled: !_enviando,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Motivo (mínimo $minLetrasMotivo letras)',
                errorText: _errorMotivo,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            if (_errorEnvio != null) CajaError(_errorEnvio!),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            onPressed: _enviando ? null : _registrar,
            child: _enviando
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Registrar falta'),
          ),
        ),
      ),
    );
  }
}
