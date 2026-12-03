// lib/features/dotacion/dotacion_tab.dart
// Pestaña "Dotación" del panel de monitoreo: puestos del día con
// "presentes / dotación", chip "Falta dotación" y el desglose. Al tocar un
// puesto se abren sus faltistas. "Fijar dotación" solo para monitoreo y
// jefe_operaciones.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/responsivo.dart';
import '../../core/tema.dart';
import '../monitoreo/comunes.dart';
import 'dotacion_service.dart';
import 'dotacion_widgets.dart';
import 'faltistas_puesto_page.dart';

class DotacionTab extends StatefulWidget {
  final bool puedeFijar;

  const DotacionTab({super.key, required this.puedeFijar});

  @override
  State<DotacionTab> createState() => _DotacionTabState();
}

class _DotacionTabState extends State<DotacionTab>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const DotacionService();

  late final String _hoy = hoyHonduras();
  late String _fecha = _hoy;
  List<DotacionPuesto> _puestos = [];
  bool _cargando = true;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final r = await _servicio.dotacionDelDia(_fecha);
      if (mounted) setState(() => _puestos = r);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _abrir(DotacionPuesto p) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FaltistasPuestoPage(puesto: p, fecha: _fecha),
      ),
    );
  }

  Future<void> _fijar(DotacionPuesto p) async {
    final nueva = await showDialog<int>(
      context: context,
      builder: (_) => _DialogoDotacion(puesto: p),
    );
    if (nueva == null || !mounted) return;
    try {
      await _servicio.fijarDotacion(puestoId: p.puestoId, dotacion: nueva);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Dotación de ${p.puestoNombre}: $nueva.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(mensajeDeError(e))));
    }
    if (mounted) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final resumen = resumenDotacion(_puestos);
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          SelectorFechaDotacion(
            fecha: _fecha,
            hoy: _hoy,
            habilitado: !_cargando,
            alCambiar: (f) {
              setState(() => _fecha = f);
              _cargar();
            },
          ),
          const SizedBox(height: 8),
          if (_cargando) const LinearProgressIndicator(),
          if (_error != null) CajaError(_error!, alReintentar: _cargar),
          if (!_cargando && _error == null)
            Padding(
              padding: const EdgeInsets.all(4),
              child: Text(
                _puestos.isEmpty
                    ? 'No hay puestos para esa fecha.'
                    : '${_puestos.length} puesto(s) · '
                          '${resumen.incompletas} con falta de dotación',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          CuadriculaTarjetas(
            espacio: 8,
            children: [for (final p in _puestos) _tarjeta(context, p)],
          ),
        ],
      ),
    );
  }

  Widget _tarjeta(BuildContext context, DotacionPuesto p) {
    final tema = Theme.of(context);
    final est = context.estados;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: p.faltaDotacion
            ? BorderSide(color: est.alerta, width: 1.5)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _abrir(p),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.puestoNombre, style: tema.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          textoPresentesDotacion(
                            p.presentes,
                            p.dotacionRequerida,
                          ),
                          style: tema.textTheme.headlineSmall?.copyWith(
                            color: p.faltaDotacion ? est.alerta : null,
                          ),
                        ),
                        if (p.faltaDotacion)
                          Chip(
                            avatar: Icon(
                              Icons.group_remove,
                              size: 16,
                              color: est.alertaTexto,
                            ),
                            label: Text(
                              'Falta dotación',
                              style: TextStyle(color: est.alertaTexto),
                            ),
                            backgroundColor: est.alertaFondo,
                            side: BorderSide.none,
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Programados ${p.programados} · '
                      'Tardaron ${p.tardaron} · '
                      'Ausentes ${p.ausentes} · '
                      'Sin verificar ${p.sinVerificar}'
                      '${p.justificados > 0 ? ' · ${textoJustificados(p.justificados)}' : ''}',
                      style: tema.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (widget.puedeFijar)
                IconButton(
                  tooltip: 'Fijar dotación',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _fijar(p),
                ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

/// Diálogo numérico (0 a 500). Devuelve la dotación elegida o null.
class _DialogoDotacion extends StatefulWidget {
  final DotacionPuesto puesto;

  const _DialogoDotacion({required this.puesto});

  @override
  State<_DialogoDotacion> createState() => _DialogoDotacionState();
}

class _DialogoDotacionState extends State<_DialogoDotacion> {
  late final _texto = TextEditingController(
    text: '${widget.puesto.dotacionRequerida}',
  );
  String? _error;

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  void _aceptar() {
    final e = validarDotacion(_texto.text);
    if (e != null) {
      setState(() => _error = e);
      return;
    }
    Navigator.pop(context, int.parse(_texto.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Fijar dotación'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.puesto.puestoNombre),
          const SizedBox(height: 12),
          TextField(
            controller: _texto,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(3),
            ],
            decoration: InputDecoration(
              labelText: 'Guardias requeridos ($minDotacion a $maxDotacion)',
              errorText: _error,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (_) => _aceptar(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _aceptar, child: const Text('Guardar')),
      ],
    );
  }
}
