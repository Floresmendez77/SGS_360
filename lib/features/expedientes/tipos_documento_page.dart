// lib/features/expedientes/tipos_documento_page.dart
// Catálogo de tipos de documento (solo RRHH): ver, crear y editar nombre,
// vigencia en meses (o sin vigencia), obligatorio y activo.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/responsivo.dart';
import '../monitoreo/comunes.dart';
import 'expedientes_modelos.dart';
import 'expedientes_service.dart';
import 'expedientes_widgets.dart';

class TiposDocumentoPage extends StatefulWidget {
  const TiposDocumentoPage({super.key});

  @override
  State<TiposDocumentoPage> createState() => _TiposDocumentoPageState();
}

class _TiposDocumentoPageState extends State<TiposDocumentoPage> {
  final _servicio = const ExpedientesService();
  List<TipoDocumento> _tipos = [];
  bool _cargando = true;
  String? _error;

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
      final l = await _servicio.tipos(incluirInactivos: true);
      if (mounted) setState(() => _tipos = l);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _editar([TipoDocumento? t]) async {
    final ok = await mostrarFormulario<bool>(
      context,
      builder: (_) => _HojaTipo(tipo: t),
    );
    if (ok == true && mounted) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Tipos de documento')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editar(),
        icon: const Icon(Icons.add),
        label: const Text('Nuevo tipo'),
      ),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
          children: [
            if (_cargando) const LinearProgressIndicator(),
            if (_error != null) CajaError(_error!, alReintentar: _cargar),
            if (!_cargando && _error == null && _tipos.isEmpty)
              const MensajeVacio(
                icono: Icons.folder_off_outlined,
                texto: 'Todavía no hay tipos de documento.',
              ),
            for (final t in _tipos)
              Card(
                margin: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  onTap: () => _editar(t),
                  leading: Icon(
                    t.vigenciaMeses == null
                        ? Icons.description_outlined
                        : Icons.event_repeat,
                    color: t.activo
                        ? tema.colorScheme.primary
                        : tema.colorScheme.outline,
                  ),
                  title: Text(
                    t.nombre,
                    style: t.activo
                        ? null
                        : TextStyle(color: tema.colorScheme.outline),
                  ),
                  subtitle: Text(
                    [
                      textoVigencia(t.vigenciaMeses),
                      t.obligatorio ? 'Obligatorio' : 'Opcional',
                      if (!t.activo) 'Inactivo',
                    ].join(' · '),
                  ),
                  trailing: const Icon(Icons.edit_outlined),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HojaTipo extends StatefulWidget {
  final TipoDocumento? tipo;

  const _HojaTipo({this.tipo});

  @override
  State<_HojaTipo> createState() => _HojaTipoState();
}

class _HojaTipoState extends State<_HojaTipo> {
  final _form = GlobalKey<FormState>();
  late final _nombre = TextEditingController(text: widget.tipo?.nombre ?? '');
  late final _meses = TextEditingController(
    text: widget.tipo?.vigenciaMeses?.toString() ?? '',
  );
  late bool _vence = widget.tipo?.vigenciaMeses != null;
  late bool _obligatorio = widget.tipo?.obligatorio ?? true;
  late bool _activo = widget.tipo?.activo ?? true;
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    _meses.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final meses = _vence ? int.parse(_meses.text) : null;
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      const s = ExpedientesService();
      final t = widget.tipo;
      if (t == null) {
        await s.crearTipo(
          nombre: _nombre.text,
          vigenciaMeses: meses,
          obligatorio: _obligatorio,
        );
      } else {
        await s.editarTipo(
          id: t.id,
          nombre: _nombre.text,
          vigenciaMeses: meses,
          obligatorio: _obligatorio,
          activo: _activo,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final nuevo = widget.tipo == null;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: AtajosFormulario(
          alGuardar: _guardando ? null : _guardar,
          child: Form(
            key: _form,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    nuevo
                        ? 'Nuevo tipo de documento'
                        : 'Editar tipo de documento',
                    style: tema.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _nombre,
                    autofocus: true,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _guardar(),
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Nombre',
                      prefixIcon: Icon(Icons.description_outlined),
                    ),
                    validator: (v) => (v ?? '').trim().length < 2
                        ? 'Escribe el nombre del documento.'
                        : null,
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Tiene vencimiento'),
                    subtitle: Text(
                      _vence
                          ? 'Hay que renovarlo cada cierto tiempo'
                          : 'Sin vigencia',
                    ),
                    value: _vence,
                    onChanged: (v) => setState(() => _vence = v),
                  ),
                  if (_vence)
                    TextFormField(
                      controller: _meses,
                      keyboardType: TextInputType.number,
                      onFieldSubmitted: (_) => _guardar(),
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(3),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Vigencia en meses',
                        prefixIcon: Icon(Icons.event_repeat),
                      ),
                      validator: (v) {
                        final n = int.tryParse(v ?? '');
                        if (n == null || n < 1) {
                          return 'Escribe cuántos meses dura (1 o más).';
                        }
                        return null;
                      },
                    ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Obligatorio'),
                    value: _obligatorio,
                    onChanged: (v) => setState(() => _obligatorio = v),
                  ),
                  if (!nuevo)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Activo'),
                      subtitle: const Text(
                        'Si lo desactivas, deja de pedirse en los expedientes.',
                      ),
                      value: _activo,
                      onChanged: (v) => setState(() => _activo = v),
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      style: TextStyle(color: tema.colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _guardando ? null : _guardar,
                    icon: const Icon(Icons.save),
                    label: Text(_guardando ? 'Guardando…' : 'Guardar'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
