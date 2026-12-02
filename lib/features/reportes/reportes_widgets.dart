// lib/features/reportes/reportes_widgets.dart
// Piezas compartidas de reportes: chip de tipo, fila de un reporte, detalle
// en hoja inferior y un selector de fecha (hoy hacia atrás, sin futuro).
import 'package:material_ui/material_ui.dart';

import '../../core/fecha_honduras.dart';
import '../../core/tema.dart';
import 'reportes_service.dart';

/// (fondo, texto) de cada tono del chip de tipo.
(Color, Color) coloresChipReporte(
  TonoReporte tono,
  ColoresEstado est,
  ColorScheme esquema,
) => switch (tono) {
  TonoReporte.azul => (esquema.primaryContainer, esquema.onPrimaryContainer),
  TonoReporte.rojo => (est.alertaFondo, est.alertaTexto),
  TonoReporte.gris => (est.neutroFondo, est.neutroTexto),
};

class ChipTipoReporte extends StatelessWidget {
  final String tipo;

  const ChipTipoReporte({super.key, required this.tipo});

  @override
  Widget build(BuildContext context) {
    final c = chipTipoReporte(tipo);
    final (fondo, color) = coloresChipReporte(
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

class FilaReporte extends StatelessWidget {
  final ReporteJefe reporte;
  final bool mostrarJefe;
  final VoidCallback? alTocar;

  const FilaReporte({
    super.key,
    required this.reporte,
    this.mostrarJefe = false,
    this.alTocar,
  });

  @override
  Widget build(BuildContext context) {
    final r = reporte;
    final tema = Theme.of(context);
    final cuando = r.creadoEn;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: alTocar,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ChipTipoReporte(tipo: r.tipo),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      r.puestoNombre,
                      style: tema.textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (cuando != null) Text(momentoHonduras(cuando)),
                ],
              ),
              if (mostrarJefe)
                Text(r.jefeNombre, style: tema.textTheme.bodySmall),
              const SizedBox(height: 4),
              Text(
                r.texto,
                maxLines: alTocar == null ? null : 3,
                overflow: alTocar == null ? null : TextOverflow.ellipsis,
              ),
              if (r.rondaId != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      Icon(
                        Icons.share_location,
                        size: 16,
                        color: tema.colorScheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Enlazado a una ronda',
                        style: tema.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Detalle completo de un reporte en una hoja inferior.
Future<void> mostrarDetalleReporte(BuildContext context, ReporteJefe r) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final tema = Theme.of(ctx);
      final cuando = r.creadoEn;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ChipTipoReporte(tipo: r.tipo),
                  const Spacer(),
                  if (cuando != null)
                    Text(
                      '${fechaCorta(hoyHonduras(cuando))} '
                      '${horaHonduras(cuando)}',
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(r.puestoNombre, style: tema.textTheme.titleLarge),
              Text('Jefe regional: ${r.jefeNombre}'),
              if (r.rondaId != null) const Text('Enlazado a una ronda'),
              const Divider(height: 24),
              SelectableText(r.texto, style: tema.textTheme.bodyLarge),
            ],
          ),
        ),
      );
    },
  );
}

/// Botón de fecha: de hoy hacia atrás `diasAtras` días (sin fechas futuras).
class SelectorFecha extends StatelessWidget {
  final String fecha;
  final String hoy;
  final int diasAtras;
  final ValueChanged<String> alCambiar;
  final bool habilitado;

  const SelectorFecha({
    super.key,
    required this.fecha,
    required this.hoy,
    required this.alCambiar,
    this.diasAtras = maxDiasAtrasReportes,
    this.habilitado = true,
  });

  Future<void> _elegir(BuildContext context) async {
    final h = DateTime.parse(hoy);
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(fecha),
      firstDate: h.subtract(Duration(days: diasAtras)),
      lastDate: h,
    );
    if (d == null) return;
    final t = textoDeFecha(d);
    if (t != fecha) alCambiar(t);
  }

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: habilitado ? () => _elegir(context) : null,
      icon: const Icon(Icons.event),
      label: Text(
        fecha == hoy ? 'Hoy · ${fechaCorta(fecha)}' : fechaCorta(fecha),
      ),
    );
  }
}
