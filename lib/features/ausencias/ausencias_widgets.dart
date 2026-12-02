// lib/features/ausencias/ausencias_widgets.dart
// Chip del tipo de ausencia con sus colores (azul, verde, naranja, morado
// y gris oscuro para Duelo).
import 'package:material_ui/material_ui.dart';

import '../../core/tema.dart';
import 'ausencias_service.dart';

/// Morado de Vacaciones (el tema no lo trae): (fondo, texto).
const moradoClaro = (Color(0xFFEADDFF), Color(0xFF4A148C));
const moradoOscuro = (Color(0xFF4A2A6B), Color(0xFFE9DDFF));

/// Gris oscuro de Duelo: (fondo, texto).
const grisDueloClaro = (Color(0xFF424242), Color(0xFFFFFFFF));
const grisDueloOscuro = (Color(0xFF616161), Color(0xFFFFFFFF));

/// (fondo, texto) de cada tono.
(Color, Color) coloresChipAusencia(
  TonoAusencia tono,
  ColoresEstado est,
  ColorScheme esquema,
) => switch (tono) {
  TonoAusencia.azul => (esquema.primaryContainer, esquema.onPrimaryContainer),
  TonoAusencia.verde => (est.okFondo, est.okTexto),
  TonoAusencia.naranja => (est.tardeFondo, est.tardeTexto),
  TonoAusencia.morado =>
    esquema.brightness == Brightness.dark ? moradoOscuro : moradoClaro,
  TonoAusencia.grisOscuro =>
    esquema.brightness == Brightness.dark ? grisDueloOscuro : grisDueloClaro,
};

class ChipTipoAusencia extends StatelessWidget {
  final String tipo;

  /// Texto distinto al nombre del tipo (por ejemplo "Incapacidad hasta 05/12").
  final String? texto;

  const ChipTipoAusencia({super.key, required this.tipo, this.texto});

  @override
  Widget build(BuildContext context) {
    final c = chipTipoAusencia(tipo);
    final (fondo, color) = coloresChipAusencia(
      c.tono,
      context.estados,
      Theme.of(context).colorScheme,
    );
    return Chip(
      avatar: Icon(Icons.event_available, size: 16, color: color),
      label: Text(texto ?? c.texto, style: TextStyle(color: color)),
      backgroundColor: fondo,
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
    );
  }
}
