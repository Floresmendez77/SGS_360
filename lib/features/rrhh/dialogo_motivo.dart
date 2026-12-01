// lib/features/rrhh/dialogo_motivo.dart
// Diálogo de confirmación que exige un motivo (mínimo 5 letras, igual que el
// servidor). Devuelve el motivo si se confirma, o null si se cancela.
import 'package:material_ui/material_ui.dart';

import 'rrhh_service.dart';

Future<String?> pedirMotivoYConfirmar(
  BuildContext context, {
  required String titulo,
  required String resumen,
  required String textoBoton,
  String? ayuda,
  Widget? extra,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _DialogoMotivo(
      titulo: titulo,
      resumen: resumen,
      textoBoton: textoBoton,
      ayuda: ayuda,
      extra: extra,
    ),
  );
}

class _DialogoMotivo extends StatefulWidget {
  final String titulo;
  final String resumen;
  final String textoBoton;
  final String? ayuda;
  final Widget? extra;

  const _DialogoMotivo({
    required this.titulo,
    required this.resumen,
    required this.textoBoton,
    required this.ayuda,
    this.extra,
  });

  @override
  State<_DialogoMotivo> createState() => _DialogoMotivoState();
}

class _DialogoMotivoState extends State<_DialogoMotivo> {
  final _motivo = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  void _confirmar() {
    final error = validarMotivo(_motivo.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(_motivo.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.titulo),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.resumen),
            if (widget.ayuda != null) ...[
              const SizedBox(height: 8),
              Text(widget.ayuda!, style: Theme.of(context).textTheme.bodySmall),
            ],
            if (widget.extra != null) ...[
              const SizedBox(height: 12),
              widget.extra!,
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _motivo,
              autofocus: true,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Motivo (mínimo $minLetrasMotivo letras)',
                errorText: _error,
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
        FilledButton(onPressed: _confirmar, child: Text(widget.textoBoton)),
      ],
    );
  }
}
