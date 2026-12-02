// lib/features/reportes_ausencia/reportes_ausencia_widgets.dart
// Chips de estado (azul Pendiente, verde Verificado, rojo Rechazado) y de
// tipo, fila de lista y la tarjeta con las reglas de baja automática.
import 'package:material_ui/material_ui.dart';

import '../../core/fecha_honduras.dart';
import '../../core/tema.dart';
import '../ausencias/ausencias_widgets.dart';
import 'reportes_ausencia_service.dart';

/// (fondo, texto) de cada tono de estado.
(Color, Color) coloresEstadoReporte(
  TonoEstadoReporte tono,
  ColoresEstado est,
  ColorScheme esquema,
) => switch (tono) {
  TonoEstadoReporte.azul => (
    esquema.primaryContainer,
    esquema.onPrimaryContainer,
  ),
  TonoEstadoReporte.verde => (est.okFondo, est.okTexto),
  TonoEstadoReporte.rojo => (est.alertaFondo, est.alertaTexto),
};

class ChipEstadoReporte extends StatelessWidget {
  final String estado;

  const ChipEstadoReporte(this.estado, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = chipEstadoReporte(estado);
    final (fondo, color) = coloresEstadoReporte(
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

/// Incapacidad en azul; fallecimiento con el gris de Duelo.
class ChipTipoReporte extends StatelessWidget {
  final String tipo;

  const ChipTipoReporte(this.tipo, {super.key});

  @override
  Widget build(BuildContext context) => ChipTipoAusencia(
    tipo: tipo == 'fallecimiento_familiar' ? 'duelo' : tipo,
    texto: nombreTipoReporte(tipo),
  );
}

class FilaReporteAusencia extends StatelessWidget {
  final ReporteAusencia r;
  final VoidCallback? alTocar;

  const FilaReporteAusencia(this.r, {super.key, this.alTocar});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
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
                  Expanded(
                    child: Text(r.nombre, style: tema.textTheme.titleMedium),
                  ),
                  ChipEstadoReporte(r.estado),
                ],
              ),
              Text(
                '${r.codigoCarnet.isEmpty ? '' : '${r.codigoCarnet} · '}'
                '${r.puestoNombre}',
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ChipTipoReporte(r.tipo),
                  Text(
                    '${r.rango} · ${r.dias == 1 ? '1 día' : '${r.dias} días'}',
                  ),
                ],
              ),
              Text(
                'Reportó: ${r.reportadoPorNombre}'
                '${r.creadoEn == null ? '' : ' · ${momentoHonduras(r.creadoEn!)}'}',
                style: tema.textTheme.bodySmall,
              ),
              if (r.notaResolucion != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Nota de RRHH: ${r.notaResolucion}',
                    style: tema.textTheme.bodyMedium?.copyWith(
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tarjeta con las reglas de la baja automática.
class ReglasBajaCard extends StatelessWidget {
  const ReglasBajaCard({super.key});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Card(
      color: tema.colorScheme.surfaceContainerHighest,
      child: ExpansionTile(
        leading: const Icon(Icons.info_outline),
        title: const Text('¿Cuándo se da de baja a un guardia?'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final r in reglasBajaAutomatica)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('• '),
                  Expanded(child: Text(r)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
