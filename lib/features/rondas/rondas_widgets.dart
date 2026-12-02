// lib/features/rondas/rondas_widgets.dart
// Piezas compartidas de rondas: chip de situación, contadores del día, fila
// de una parada, aviso del servidor en diálogo y exportar un widget a PNG.
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/errores.dart';
import '../../core/tema.dart';
import 'rondas_service.dart';

/// (fondo, texto) de cada tono: gris Pendiente, azul En curso, verde
/// Completa, naranja Incompleta, rojo Sin ronda.
(Color, Color) coloresChipRonda(
  TonoRonda tono,
  ColoresEstado est,
  ColorScheme esquema,
) => switch (tono) {
  TonoRonda.gris => (est.neutroFondo, est.neutroTexto),
  TonoRonda.azul => (esquema.primaryContainer, esquema.onPrimaryContainer),
  TonoRonda.verde => (est.okFondo, est.okTexto),
  TonoRonda.naranja => (est.tardeFondo, est.tardeTexto),
  TonoRonda.rojo => (est.alertaFondo, est.alertaTexto),
};

class ChipRonda extends StatelessWidget {
  final String situacion;

  const ChipRonda({super.key, required this.situacion});

  @override
  Widget build(BuildContext context) {
    final c = chipRonda(situacion);
    final (fondo, color) = coloresChipRonda(
      c.tono,
      context.estados,
      Theme.of(context).colorScheme,
    );
    return Chip(
      label: Text(c.texto, style: TextStyle(color: color)),
      backgroundColor: fondo,
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
    );
  }
}

/// Contadores del día: completas, incompletas, sin ronda, en curso y
/// pendientes.
class ContadoresRonda extends StatelessWidget {
  final List<ParadaRonda> rondas;
  final bool mostrarEnCurso;

  const ContadoresRonda({
    super.key,
    required this.rondas,
    this.mostrarEnCurso = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = contarRondas(rondas);
    final est = context.estados;
    final esquema = Theme.of(context).colorScheme;
    Widget caja(int n, String texto, TonoRonda tono) {
      final (fondo, color) = coloresChipRonda(tono, est, esquema);
      return Expanded(
        child: Card(
          color: fondo,
          margin: const EdgeInsets.all(3),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
            child: Column(
              children: [
                Text(
                  '$n',
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(color: color),
                ),
                Text(
                  texto,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: color, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        caja(c.completas, 'Completas', TonoRonda.verde),
        caja(c.incompletas, 'Incompletas', TonoRonda.naranja),
        caja(c.sinRonda, 'Sin ronda', TonoRonda.rojo),
        if (mostrarEnCurso) caja(c.enCurso, 'En curso', TonoRonda.azul),
        caja(c.pendientes, 'Pendientes', TonoRonda.gris),
      ],
    );
  }
}

/// Una parada: jefe (opcional), puesto, hora esperada, puntos, minutos y
/// chip de situación.
class FilaRonda extends StatelessWidget {
  final ParadaRonda ronda;
  final bool mostrarJefe;
  final VoidCallback? alTocar;

  const FilaRonda({
    super.key,
    required this.ronda,
    this.mostrarJefe = true,
    this.alTocar,
  });

  @override
  Widget build(BuildContext context) {
    final r = ronda;
    final tema = Theme.of(context);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: alTocar,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              if (!mostrarJefe) ...[
                CircleAvatar(child: Text('${r.orden}')),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mostrarJefe ? r.jefeNombre : r.puestoNombre,
                      style: tema.textTheme.titleMedium,
                    ),
                    if (mostrarJefe) Text(r.puestoNombre),
                    Text(
                      'Hora esperada: ${r.horaEsperada ?? 'sin hora'}',
                      style: tema.textTheme.bodySmall,
                    ),
                    Text(
                      '${r.textoPuntosRonda} · ${r.textoMinutos}',
                      style: tema.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              ChipRonda(situacion: r.situacion),
            ],
          ),
        ),
      ),
    );
  }
}

/// Muestra un mensaje (por ejemplo, el del servidor tal cual) en un diálogo.
Future<void> mostrarAviso(
  BuildContext context, {
  required String titulo,
  required String mensaje,
  IconData icono = Icons.info_outline,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(icono),
      title: Text(titulo),
      content: Text(mensaje),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Entendido'),
        ),
      ],
    ),
  );
}

/// Exporta como PNG el widget envuelto en un RepaintBoundary con `clave` y lo
/// comparte con share_plus (igual que el carnet del guardia).
Future<void> compartirComoPng({
  required GlobalKey clave,
  required String nombreArchivo,
  required String asunto,
}) async {
  final borde =
      clave.currentContext?.findRenderObject() as RenderRepaintBoundary?;
  if (borde == null) throw const AvisoUsuario('No se pudo crear la imagen.');
  final imagen = await borde.toImage(pixelRatio: 3);
  final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
  imagen.dispose();
  if (datos == null) throw const AvisoUsuario('No se pudo crear la imagen.');
  await SharePlus.instance.share(
    ShareParams(
      files: [
        XFile.fromData(
          datos.buffer.asUint8List(),
          mimeType: 'image/png',
          name: nombreArchivo,
        ),
      ],
      fileNameOverrides: [nombreArchivo],
      subject: asunto,
    ),
  );
}

/// Nombre de archivo seguro a partir de un texto.
String nombreArchivoSeguro(String texto) {
  final limpio = texto
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9áéíóúñü]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  return limpio.isEmpty ? 'punto' : limpio;
}
