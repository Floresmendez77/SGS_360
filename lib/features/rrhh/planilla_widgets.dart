// lib/features/rrhh/planilla_widgets.dart
// Tarjetas de planilla compartidas: totales, línea por guardia y ayuda.
import 'package:material_ui/material_ui.dart';

import 'planilla_service.dart';

/// Ayuda visible con la regla de negocio y el rótulo "Cálculo de referencia".
class AyudaPlanilla extends StatelessWidget {
  const AyudaPlanilla({super.key});

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Card(
      color: esquema.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cálculo de referencia',
              style: TextStyle(
                color: esquema.onSecondaryContainer,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              reglaPlanilla,
              style: TextStyle(color: esquema.onSecondaryContainer),
            ),
          ],
        ),
      ),
    );
  }
}

class TotalesPlanillaCard extends StatelessWidget {
  final TotalesPlanilla totales;

  const TotalesPlanillaCard(this.totales, {super.key});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final t = totales;
    Widget dato(String etiqueta, String valor, {bool grande = false}) =>
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(etiqueta, style: tema.textTheme.bodySmall),
              Text(
                valor,
                style: grande
                    ? tema.textTheme.titleLarge
                    : tema.textTheme.titleMedium,
              ),
            ],
          ),
        );
    return Card(
      color: tema.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                dato('Guardias', '${t.guardias}'),
                dato('Días de descuento', '${t.diasDescuento}'),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                dato('Bruto', formatoLempiras(t.bruto)),
                dato('Descuento', formatoLempiras(t.descuento)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                dato('Neto a pagar', formatoLempiras(t.neto), grande: true),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class LineaPlanillaCard extends StatelessWidget {
  final LineaPlanilla linea;

  const LineaPlanillaCard(this.linea, {super.key});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final l = linea;
    final pendientes = l.tardanzasPendientes ?? 0;
    final alerta = l.sinSalario || pendientes > 0;
    Widget par(String etiqueta, String valor, {Color? color}) => SizedBox(
      width: 150,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Expanded(child: Text(etiqueta, style: tema.textTheme.bodySmall)),
            Text(
              valor,
              style: TextStyle(fontWeight: FontWeight.w600, color: color),
            ),
            const SizedBox(width: 12),
          ],
        ),
      ),
    );
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: alerta
            ? BorderSide(color: esquema.error, width: 1.5)
            : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(l.nombre, style: tema.textTheme.titleMedium),
                ),
                Text(
                  formatoLempiras(l.neto),
                  style: tema.textTheme.titleMedium?.copyWith(
                    color: esquema.primary,
                  ),
                ),
              ],
            ),
            if (l.sinSalario)
              Text(
                'Sin salario fijado',
                style: TextStyle(
                  color: esquema.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            if (pendientes > 0)
              Text(
                '$pendientes tardanza(s) por resolver',
                style: TextStyle(
                  color: esquema.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            const SizedBox(height: 6),
            Wrap(
              children: [
                par('Programados', '${l.diasProgramados}'),
                par('Verificados', '${l.diasVerificados}'),
                par('Ausencias', '${l.ausencias}'),
                par('Salidas antes', '${l.salidasAnticipadas}'),
                par('Tard. no comp.', '${l.tardanzasNoCompensadas}'),
                par(
                  'Días descuento',
                  '${l.diasDescuento}',
                  color: l.diasDescuento > 0 ? esquema.error : null,
                ),
                par('Días a pagar', '${l.diasAPagar}'),
              ],
            ),
            const Divider(),
            _monto(
              context,
              'Salario diario',
              l.sinSalario ? '—' : formatoLempiras(l.salarioDiario!),
            ),
            _monto(context, 'Bruto', formatoLempiras(l.bruto)),
            _monto(context, 'Descuento', '− ${formatoLempiras(l.descuento)}'),
            _monto(context, 'Neto', formatoLempiras(l.neto), negrita: true),
          ],
        ),
      ),
    );
  }

  Widget _monto(
    BuildContext context,
    String etiqueta,
    String valor, {
    bool negrita = false,
  }) => Row(
    children: [
      Expanded(child: Text(etiqueta)),
      Text(
        valor,
        style: TextStyle(
          fontWeight: negrita ? FontWeight.bold : FontWeight.w500,
        ),
      ),
    ],
  );
}
