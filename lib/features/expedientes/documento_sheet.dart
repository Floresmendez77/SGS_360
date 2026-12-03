// lib/features/expedientes/documento_sheet.dart
// Hoja para registrar (o reemplazar) un documento del expediente: fecha de
// emisión (obligatoria si el tipo vence), vencimiento calculado y archivo
// opcional (PDF, o foto con cámara o galería; máx. 5 MB). Primero se sube el
// archivo y luego se llama a registrar_documento con su ruta.
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/responsivo.dart';
import 'expedientes_modelos.dart';
import 'expedientes_service.dart';

/// Devuelve true si se registró el documento.
Future<bool?> mostrarRegistrarDocumento(
  BuildContext context, {
  required String guardiaId,
  required DocumentoExpediente documento,
}) => mostrarFormulario<bool>(
  context,
  builder: (_) => _HojaDocumento(guardiaId: guardiaId, documento: documento),
);

class _HojaDocumento extends StatefulWidget {
  final String guardiaId;
  final DocumentoExpediente documento;

  const _HojaDocumento({required this.guardiaId, required this.documento});

  @override
  State<_HojaDocumento> createState() => _HojaDocumentoState();
}

class _HojaDocumentoState extends State<_HojaDocumento> {
  String? _emision;
  ArchivoElegido? _archivo;
  bool _guardando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _emision = widget.documento.fechaEmision;
  }

  int? get _vigencia => widget.documento.vigenciaMeses;

  Future<void> _elegirFecha() async {
    final hoy = DateTime.parse(hoyHonduras());
    final d = await showDatePicker(
      context: context,
      initialDate: _emision != null ? DateTime.parse(_emision!) : hoy,
      firstDate: DateTime(hoy.year - 30),
      lastDate: hoy,
      helpText: 'Fecha de emisión',
    );
    if (d != null && mounted) setState(() => _emision = textoDeFecha(d));
  }

  Future<void> _elegirPdf() async {
    try {
      final f = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
      );
      if (f == null) return;
      final largo = await f.length() ?? 0;
      final err = validarArchivo(f.name, largo);
      if (err != null) throw AvisoUsuario(err);
      final bytes = await f.readAsBytes();
      if (mounted) setState(() => _archivo = ArchivoElegido(f.name, bytes));
    } catch (e) {
      if (mounted) setState(() => _error = _textoError(e));
    }
  }

  Future<void> _elegirFoto(ImageSource origen) async {
    try {
      final x = await ImagePicker().pickImage(
        source: origen,
        maxWidth: 2000,
        imageQuality: 75,
      );
      if (x == null) return;
      final bytes = await x.readAsBytes();
      // Algunas galerías no dan extensión: se asume JPG.
      final nombre = extensionArchivo(x.name) == null
          ? '${x.name}.jpg'
          : x.name;
      final err = validarArchivo(nombre, bytes.length);
      if (err != null) throw AvisoUsuario(err);
      if (mounted) setState(() => _archivo = ArchivoElegido(nombre, bytes));
    } catch (e) {
      if (mounted) setState(() => _error = _textoError(e));
    }
  }

  String _textoError(Object e) => e is PlatformException
      ? 'No se pudo abrir la cámara o los archivos. Revisa los permisos en '
            'Ajustes del celular.'
      : mensajeDeError(e);

  Future<void> _guardar() async {
    final err = validarFechaEmision(
      _emision,
      vigenciaMeses: _vigencia,
      hoy: hoyHonduras(),
    );
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      final vence = await const ExpedientesService().registrarDocumento(
        guardiaId: widget.guardiaId,
        documento: widget.documento,
        fechaEmision: _emision,
        archivo: _archivo,
      );
      if (!mounted) return;
      final m = ScaffoldMessenger.of(context);
      Navigator.pop(context, true);
      m.showSnackBar(
        SnackBar(
          content: Text(
            vence == null
                ? '${widget.documento.nombre} registrado.'
                : '${widget.documento.nombre} registrado. '
                      'Vence el ${fechaCorta(vence)}.',
          ),
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final d = widget.documento;
    final vence = vencimientoCalculado(_emision, _vigencia);
    return AtajosFormulario(
      alGuardar: _guardando ? null : _guardar,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  d.entregado
                      ? 'Reemplazar ${d.nombre}'
                      : 'Registrar ${d.nombre}',
                  style: tema.textTheme.titleLarge,
                ),
                Text(
                  _vigencia == null
                      ? 'Este documento no vence.'
                      : 'Vigencia: ${textoVigencia(_vigencia)}.',
                  style: tema.textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                InkWell(
                  onTap: _guardando ? null : _elegirFecha,
                  borderRadius: BorderRadius.circular(12),
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: _vigencia == null
                          ? 'Fecha de emisión (opcional)'
                          : 'Fecha de emisión',
                      prefixIcon: const Icon(Icons.event),
                      suffixIcon: const Icon(Icons.calendar_month),
                    ),
                    child: Text(
                      _emision == null ? 'Elegir fecha' : fechaCorta(_emision!),
                    ),
                  ),
                ),
                if (vence != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      children: [
                        Icon(
                          Icons.event_available,
                          color: tema.colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Vencerá el ${fechaCorta(vence)}',
                            style: tema.textTheme.titleSmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
                Text('Archivo (opcional)', style: tema.textTheme.labelLarge),
                const SizedBox(height: 4),
                Text(
                  'PDF, JPG o PNG de máximo 5 MB.'
                  '${d.tieneArchivo && _archivo == null ? ' Si no eliges uno nuevo, se conserva el actual.' : ''}',
                  style: tema.textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                if (_archivo != null)
                  Card(
                    child: ListTile(
                      leading: Icon(
                        extensionArchivo(_archivo!.nombre) == 'pdf'
                            ? Icons.picture_as_pdf
                            : Icons.image_outlined,
                      ),
                      title: Text(
                        _archivo!.nombre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${(_archivo!.bytes.length / 1024).ceil()} KB',
                      ),
                      trailing: IconButton(
                        tooltip: 'Quitar archivo',
                        icon: const Icon(Icons.close),
                        onPressed: _guardando
                            ? null
                            : () => setState(() => _archivo = null),
                      ),
                    ),
                  ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _guardando ? null : _elegirPdf,
                      icon: const Icon(Icons.attach_file),
                      label: Text(kIsWeb ? 'Elegir archivo' : 'Archivo'),
                    ),
                    // En la web el archivo se elige del computador (bytes).
                    if (!kIsWeb) ...[
                      OutlinedButton.icon(
                        onPressed: _guardando
                            ? null
                            : () => _elegirFoto(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const Text('Cámara'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _guardando
                            ? null
                            : () => _elegirFoto(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Galería'),
                      ),
                    ],
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(color: tema.colorScheme.error),
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _guardando ? null : _guardar,
                  icon: _guardando
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save),
                  label: Text(_guardando ? 'Guardando…' : 'Guardar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
