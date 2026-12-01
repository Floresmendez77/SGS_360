// lib/features/supervisor/novedad_page.dart
// Formulario "Registrar novedad": texto, interruptor Grave y foto opcional
// (solo cámara). Al guardar con éxito cierra devolviendo true.
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import 'foto_en_vivo.dart';
import 'novedades_service.dart';

class NovedadPage extends StatefulWidget {
  final String visitaId;

  const NovedadPage({super.key, required this.visitaId});

  @override
  State<NovedadPage> createState() => _NovedadPageState();
}

class _NovedadPageState extends State<NovedadPage> {
  final _servicio = const NovedadesService();
  final _texto = TextEditingController();

  bool _grave = false;
  Uint8List? _foto;
  String? _errorTexto;
  String? _error;
  String? _progreso; // no nulo mientras se guarda

  bool get _ocupado => _progreso != null;

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  Future<void> _tomarFoto() async {
    setState(() => _error = null);
    try {
      final foto = await tomarFotoEnVivo();
      if (foto != null && mounted) setState(() => _foto = foto);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    }
  }

  Future<void> _guardar() async {
    final errorTexto = validarTextoNovedad(_texto.text);
    setState(() {
      _errorTexto = errorTexto;
      _error = null;
    });
    if (errorTexto != null) return;

    setState(
      () => _progreso = _foto == null ? 'Guardando…' : 'Subiendo foto…',
    );
    try {
      await _servicio.registrar(
        visitaId: widget.visitaId,
        texto: _texto.text,
        grave: _grave,
        foto: _foto,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _progreso = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final foto = _foto;
    return Scaffold(
      appBar: AppBar(title: const Text('Registrar novedad')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _texto,
            enabled: !_ocupado,
            minLines: 3,
            maxLines: 8,
            maxLength: maxLetrasNovedad,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: '¿Qué pasó?',
              hintText: 'Describe la novedad (mínimo $minLetrasNovedad letras)',
              errorText: _errorTexto,
              border: const OutlineInputBorder(),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Grave'),
            subtitle: const Text('El servidor generará una alerta.'),
            value: _grave,
            onChanged: _ocupado ? null : (v) => setState(() => _grave = v),
          ),
          const SizedBox(height: 8),
          if (foto != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(foto, height: 220, fit: BoxFit.cover),
            ),
            Row(
              children: [
                TextButton.icon(
                  onPressed: _ocupado ? null : _tomarFoto,
                  icon: const Icon(Icons.photo_camera),
                  label: const Text('Tomar otra'),
                ),
                TextButton.icon(
                  onPressed: _ocupado ? null : () => setState(() => _foto = null),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Quitar foto'),
                ),
              ],
            ),
          ] else
            OutlinedButton.icon(
              onPressed: _ocupado ? null : _tomarFoto,
              icon: const Icon(Icons.photo_camera),
              label: const Text('Tomar foto (opcional)'),
            ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: esquema.errorContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _error!,
                style: TextStyle(color: esquema.onErrorContainer),
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_ocupado) ...[
                const LinearProgressIndicator(),
                const SizedBox(height: 4),
                Text(_progreso!, textAlign: TextAlign.center),
                const SizedBox(height: 8),
              ],
              FilledButton(
                onPressed: _ocupado ? null : _guardar,
                child: const Text('Guardar novedad'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
