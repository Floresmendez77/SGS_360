// lib/features/ausencias/registrar_ausencia_page.dart
// "Registrar ausencia" (solo RRHH): buscador del guardia por nombre o
// carnet, tipo (con su efecto en planilla), fechas desde/hasta y motivo de
// 5 a 500 caracteres. Antes de guardar muestra "N días, del X al Y" y pide
// confirmar. Al guardar cierra devolviendo true.
import 'package:material_ui/material_ui.dart';

import '../../core/responsivo.dart';
import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/tema.dart';
import '../guardias/guardias_service.dart';
import '../guardias/guardias_tab.dart' show coincideGuardia;
import '../monitoreo/comunes.dart';
import 'ausencias_service.dart';
import 'ausencias_widgets.dart';

class RegistrarAusenciaPage extends StatefulWidget {
  const RegistrarAusenciaPage({super.key});

  @override
  State<RegistrarAusenciaPage> createState() => _RegistrarAusenciaPageState();
}

class _RegistrarAusenciaPageState extends State<RegistrarAusenciaPage> {
  final _servicio = const AusenciasService();
  final _busqueda = TextEditingController();
  final _motivo = TextEditingController();

  List<GuardiaResumen> _guardias = [];
  bool _cargando = true;
  String? _errorCarga;

  GuardiaResumen? _guardia;
  String _tipo = 'incapacidad';
  late String _desde = hoyHonduras();
  late String _hasta = _desde;
  String? _errorMotivo;
  String? _errorEnvio;
  bool _enviando = false;

  @override
  void initState() {
    super.initState();
    _busqueda.addListener(() => setState(() {}));
    _motivo.addListener(() => setState(() {}));
    _cargar();
  }

  @override
  void dispose() {
    _busqueda.dispose();
    _motivo.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _errorCarga = null;
    });
    try {
      final l = await const GuardiasService().listar();
      if (mounted) {
        setState(() => _guardias = l.where((g) => g.activo).toList());
      }
    } catch (e) {
      if (mounted) setState(() => _errorCarga = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _elegirFecha({required bool desde}) async {
    final hoy = DateTime.parse(hoyHonduras());
    final actual = DateTime.parse(desde ? _desde : _hasta);
    final d = await showDatePicker(
      context: context,
      initialDate: actual,
      firstDate: hoy.subtract(const Duration(days: 365)),
      lastDate: hoy.add(const Duration(days: 365)),
      helpText: desde ? 'Desde' : 'Hasta',
    );
    if (d == null || !mounted) return;
    final t = textoDeFecha(d);
    setState(() {
      if (desde) {
        _desde = t;
        if (_hasta.compareTo(t) < 0) _hasta = t;
      } else {
        _hasta = t;
      }
    });
  }

  Future<void> _guardar() async {
    final errorFechas = validarFechasAusencia(_desde, _hasta, tipo: _tipo);
    setState(() {
      _errorMotivo = validarMotivoAusencia(_motivo.text);
      _errorEnvio = _guardia == null ? 'Elige un guardia.' : errorFechas;
    });
    if (_errorMotivo != null || _errorEnvio != null) return;
    final g = _guardia!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirmar ausencia'),
        content: Text(
          '${nombreTipoAusencia(_tipo)} de ${g.nombre}\n\n'
          '${resumenAusencia(_desde, _hasta)}\n\n'
          '${efectoEnPlanilla(_tipo)}',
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
      await _servicio.registrar(
        guardiaId: g.id,
        tipo: _tipo,
        desde: _desde,
        hasta: _hasta,
        motivo: _motivo.text,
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
    final errorFechas = validarFechasAusencia(_desde, _hasta, tipo: _tipo);
    final motivoOk = validarMotivoAusencia(_motivo.text) == null;
    return AtajosFormulario(
      alGuardar: _enviando ? null : _guardar,
      child: Scaffold(
        appBar: AppBar(title: const Text('Registrar ausencia')),
        body: AnchoFormulario(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Guardia', style: tema.textTheme.titleSmall),
              const SizedBox(height: 6),
              if (_guardia != null)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.person),
                    title: Text(_guardia!.nombre),
                    subtitle: Text(
                      [
                        if (_guardia!.codigoCarnet.isNotEmpty)
                          _guardia!.codigoCarnet,
                        _guardia!.puesto ?? 'Sin puesto vigente',
                      ].join(' · '),
                    ),
                    trailing: TextButton(
                      onPressed: _enviando
                          ? null
                          : () => setState(() => _guardia = null),
                      child: const Text('Cambiar'),
                    ),
                  ),
                )
              else
                _buscador(context),
              const SizedBox(height: 16),
              Text('Tipo', style: tema.textTheme.titleSmall),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final t in tiposAusencia)
                    ChoiceChip(
                      label: Text(nombreTipoAusencia(t)),
                      selected: _tipo == t,
                      onSelected: _enviando
                          ? null
                          : (_) => setState(() => _tipo = t),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Card(
                color: _tipo == 'permiso_sin_goce'
                    ? est.tardeFondo
                    : est.okFondo,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ChipTipoAusencia(tipo: _tipo),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          efectoEnPlanilla(_tipo),
                          style: TextStyle(
                            color: _tipo == 'permiso_sin_goce'
                                ? est.tardeTexto
                                : est.okTexto,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _enviando
                          ? null
                          : () => _elegirFecha(desde: true),
                      icon: const Icon(Icons.event),
                      label: Text('Desde ${fechaCorta(_desde)}'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _enviando
                          ? null
                          : () => _elegirFecha(desde: false),
                      icon: const Icon(Icons.event),
                      label: Text('Hasta ${fechaCorta(_hasta)}'),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(4),
                child: Text(
                  errorFechas ?? resumenAusencia(_desde, _hasta),
                  style: TextStyle(
                    color: errorFechas == null ? null : est.alerta,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _motivo,
                enabled: !_enviando,
                minLines: 3,
                maxLines: 6,
                maxLength: maxCaracteresMotivo,
                textCapitalization: TextCapitalization.sentences,
                buildCounter:
                    (
                      _, {
                      required currentLength,
                      required isFocused,
                      maxLength,
                    }) => Text(
                      contadorMotivo(_motivo.text),
                      style: TextStyle(
                        color: motivoOk ? est.neutro : est.alerta,
                      ),
                    ),
                decoration: InputDecoration(
                  labelText: 'Motivo',
                  helperText: 'Mínimo $minCaracteresMotivo caracteres.',
                  errorText: _errorMotivo,
                  border: const OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 8),
              if (_errorEnvio != null) CajaError(_errorEnvio!),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton(
              onPressed: _enviando ? null : _guardar,
              child: _enviando
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Guardar ausencia'),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buscador(BuildContext context) {
    final texto = _busqueda.text.trim();
    final resultados = texto.isEmpty
        ? const <GuardiaResumen>[]
        : _guardias.where((g) => coincideGuardia(g, texto)).take(8).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _busqueda,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            labelText: 'Buscar por nombre o carnet',
            border: OutlineInputBorder(),
          ),
        ),
        if (_cargando) const LinearProgressIndicator(),
        if (_errorCarga != null) CajaError(_errorCarga!, alReintentar: _cargar),
        if (texto.isNotEmpty && resultados.isEmpty && !_cargando)
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text('Ningún guardia activo coincide.'),
          ),
        for (final g in resultados)
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(g.nombre),
            subtitle: Text(
              [
                if (g.codigoCarnet.isNotEmpty) g.codigoCarnet,
                g.puesto ?? 'Sin puesto vigente',
              ].join(' · '),
            ),
            onTap: () => setState(() {
              _guardia = g;
              _busqueda.clear();
            }),
          ),
      ],
    );
  }
}
