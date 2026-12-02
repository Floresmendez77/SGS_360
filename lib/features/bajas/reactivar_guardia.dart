// lib/features/bajas/reactivar_guardia.dart
// "Reactivar" (rrhh y jefe_operaciones): pide el motivo, llama
// reactivar_guardia (activo y con carnet nuevo) y ofrece abrir la pantalla
// de reasignación de puesto que ya existe. Devuelve true si se reactivó.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../guardias/editar_guardia_pages.dart' show CambiarPuestoPage;
import '../rrhh/dialogo_motivo.dart';
import 'bajas_service.dart';

Future<bool> reactivarGuardia(
  BuildContext context, {
  required String guardiaId,
  required String nombre,
}) async {
  final motivo = await pedirMotivoYConfirmar(
    context,
    titulo: 'Reactivar guardia',
    resumen:
        '$nombre quedará activo con un carnet nuevo. Después hay que '
        'asignarlo a un puesto.',
    textoBoton: 'Reactivar',
  );
  if (motivo == null || !context.mounted) return false;
  try {
    await const BajasService().reactivar(guardiaId, motivo);
  } catch (e) {
    if (context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('No se pudo reactivar'),
          content: Text(mensajeDeError(e)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
    }
    return false;
  }
  if (!context.mounted) return true;
  final asignar = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.check_circle_outline),
      title: const Text('Guardia reactivado'),
      content: Text(
        '$nombre está activo con un carnet nuevo. ¿Asignarlo a un puesto '
        'ahora?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Después'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Asignar puesto'),
        ),
      ],
    ),
  );
  if (asignar == true && context.mounted) {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CambiarPuestoPage(
          guardiaId: guardiaId,
          nombre: nombre,
          actual: null,
        ),
      ),
    );
    if (ok == true && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Puesto asignado.')));
    }
  }
  return true;
}
