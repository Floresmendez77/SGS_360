// lib/features/expedientes/expedientes_widgets.dart
// Piezas visuales de expedientes: colores e íconos de los estados, chips,
// tarjetas de totales, tarjeta de guardia con pendientes y los botones para
// avisar al jefe regional por WhatsApp o correo.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/excel_simple.dart';
import '../../core/exportar.dart';
import '../../core/fecha_honduras.dart';
import '../../core/responsivo.dart';
import '../../core/tema.dart';
import 'expedientes_modelos.dart';
import 'expedientes_service.dart';

/// Amarillo de "Por vencer" (el tema no lo trae): (fuerte, fondo, texto).
const amarilloClaro = (Color(0xFF9A7400), Color(0xFFFFF1B8), Color(0xFF5C4500));
const amarilloOscuro = (
  Color(0xFFFFD54F),
  Color(0xFF4D3F00),
  Color(0xFFFFEB99),
);

/// (fuerte, fondo, texto) de cada tono.
(Color, Color, Color) coloresTono(
  TonoDocumento tono,
  ColoresEstado est,
  ColorScheme esquema,
) => switch (tono) {
  TonoDocumento.verde => (est.ok, est.okFondo, est.okTexto),
  TonoDocumento.naranja => (est.tarde, est.tardeFondo, est.tardeTexto),
  TonoDocumento.rojo => (est.alerta, est.alertaFondo, est.alertaTexto),
  TonoDocumento.amarillo =>
    esquema.brightness == Brightness.dark ? amarilloOscuro : amarilloClaro,
  TonoDocumento.azul => (
    esquema.primary,
    esquema.primaryContainer,
    esquema.onPrimaryContainer,
  ),
  TonoDocumento.gris => (est.neutro, est.neutroFondo, est.neutroTexto),
};

IconData iconoEstado(String estado) => switch (estado) {
  'ok' => Icons.check_circle,
  'por_vencer' => Icons.schedule,
  'vencido' => Icons.error,
  'faltante' => Icons.upload_file,
  'pendiente' => Icons.hourglass_top,
  _ => Icons.remove_circle_outline,
};

/// Chip con ícono + texto (nunca solo color).
class ChipEstado extends StatelessWidget {
  final String estado;
  final String? texto;

  const ChipEstado(this.estado, {super.key, this.texto});

  @override
  Widget build(BuildContext context) {
    final (fuerte, fondo, letra) = coloresTono(
      tonoEstado(estado),
      context.estados,
      Theme.of(context).colorScheme,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(iconoEstado(estado), size: 16, color: fuerte),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              texto ?? nombreEstado(estado),
              style: TextStyle(
                color: letra,
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta de un total (Vencidos, Faltantes, Por vencer).
class TarjetaTotal extends StatelessWidget {
  final String estado;
  final String titulo;
  final int valor;
  final bool seleccionada;
  final VoidCallback? alTocar;

  const TarjetaTotal({
    super.key,
    required this.estado,
    required this.titulo,
    required this.valor,
    this.seleccionada = false,
    this.alTocar,
  });

  @override
  Widget build(BuildContext context) {
    final (fuerte, fondo, letra) = coloresTono(
      tonoEstado(estado),
      context.estados,
      Theme.of(context).colorScheme,
    );
    return Material(
      color: fondo,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: seleccionada ? fuerte : Colors.transparent,
          width: 2,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alTocar,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(iconoEstado(estado), color: fuerte),
              const SizedBox(height: 6),
              Text(
                '$valor',
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(color: letra, fontWeight: FontWeight.w700),
              ),
              Text(
                titulo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: letra, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fila con las 3 tarjetas de totales. Si hay [alElegir], tocar una
/// filtra por ese problema (tocar de nuevo quita el filtro).
class FilaTotales extends StatelessWidget {
  final TotalesDocumentos totales;
  final String? seleccion;
  final ValueChanged<String?>? alElegir;

  const FilaTotales({
    super.key,
    required this.totales,
    this.seleccion,
    this.alElegir,
  });

  @override
  Widget build(BuildContext context) {
    Widget t(String estado, String titulo, int valor) => Expanded(
      child: TarjetaTotal(
        estado: estado,
        titulo: titulo,
        valor: valor,
        seleccionada: seleccion == estado,
        alTocar: alElegir == null
            ? null
            : () => alElegir!(seleccion == estado ? null : estado),
      ),
    );
    return Row(
      children: [
        t('vencido', 'Vencidos', totales.vencidos),
        const SizedBox(width: 8),
        t('faltante', 'Faltantes', totales.faltantes),
        const SizedBox(width: 8),
        t('por_vencer', 'Por vencer', totales.porVencer),
      ],
    );
  }
}

/// Tarjeta de un guardia con sus documentos pendientes.
class TarjetaGuardiaPendiente extends StatelessWidget {
  final GuardiaPendiente guardia;
  final VoidCallback? alTocar;

  const TarjetaGuardiaPendiente({
    super.key,
    required this.guardia,
    this.alTocar,
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final gravedad = switch (guardia.gravedad) {
      0 => 'vencido',
      1 => 'faltante',
      _ => 'por_vencer',
    };
    final (fuerte, fondo, _) = coloresTono(
      tonoEstado(gravedad),
      context.estados,
      tema.colorScheme,
    );
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alTocar,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: fondo,
                    child: Text(
                      _iniciales(guardia.nombre),
                      style: TextStyle(
                        color: fuerte,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(guardia.nombre, style: tema.textTheme.titleMedium),
                        Text(
                          [
                            guardia.puestoNombre,
                            if (guardia.codigoCarnet.isNotEmpty)
                              guardia.codigoCarnet,
                          ].join(' · '),
                          style: tema.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (alTocar != null) const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final a in guardia.alertas)
                    ChipEstado(a.problema, texto: textoAlerta(a)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _iniciales(String nombre) {
  final p = nombre.trim().split(RegExp(r'\s+'));
  if (p.isEmpty || p.first.isEmpty) return '?';
  final a = p.first[0];
  final b = p.length > 1 ? p[1][0] : '';
  return '$a$b'.toUpperCase();
}

/// Encabezado de una región con sus conteos y, opcionalmente, "Avisar".
class EncabezadoRegion extends StatelessWidget {
  final RegionPendientes region;
  final bool puedeAvisar;

  const EncabezadoRegion({
    super.key,
    required this.region,
    this.puedeAvisar = false,
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final t = region.totales;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 0, 4),
      child: Row(
        children: [
          Icon(Icons.place_outlined, size: 20, color: tema.colorScheme.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(region.regionNombre, style: tema.textTheme.titleMedium),
                Text(
                  [
                    contar(t.guardias, 'guardia', 'guardias'),
                    contar(t.vencidos, 'vencido', 'vencidos'),
                    contar(t.faltantes, 'faltante', 'faltantes'),
                    '${t.porVencer} por vencer',
                  ].join(' · '),
                  style: tema.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (puedeAvisar)
            TextButton.icon(
              onPressed: () => mostrarOpcionesAviso(context, [region]),
              icon: const Icon(Icons.send, size: 18),
              label: const Text('Avisar'),
            ),
        ],
      ),
    );
  }
}

/// Botones "Enviar por WhatsApp" y "Enviar por correo".
class BotonesAviso extends StatelessWidget {
  final List<RegionPendientes> regiones;

  const BotonesAviso({super.key, required this.regiones});

  @override
  Widget build(BuildContext context) {
    final hay = regiones.any((r) => r.guardias.isNotEmpty);
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: hay
                ? () => enviarAviso(context, regiones, whatsapp: true)
                : null,
            icon: const Icon(Icons.chat),
            label: const Text('Enviar por WhatsApp'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: hay
                ? () => enviarAviso(context, regiones, whatsapp: false)
                : null,
            icon: const Icon(Icons.email_outlined),
            label: const Text('Enviar por correo'),
          ),
        ),
      ],
    );
  }
}

/// Hoja con la vista previa del mensaje y los dos botones.
Future<void> mostrarOpcionesAviso(
  BuildContext context,
  List<RegionPendientes> regiones,
) {
  return mostrarFormulario<void>(
    context,
    builder: (ctx) {
      final tema = Theme.of(ctx);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Avisar al jefe regional', style: tema.textTheme.titleLarge),
              const SizedBox(height: 4),
              const Text(
                'Se abrirá WhatsApp o tu correo con el mensaje listo. '
                'Tú eliges el contacto.',
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.4,
                ),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: tema.colorScheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: SingleChildScrollView(
                    child: Text(mensajeAviso(regiones)),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              BotonesAviso(regiones: regiones),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> enviarAviso(
  BuildContext context,
  List<RegionPendientes> regiones, {
  required bool whatsapp,
}) async {
  final mensaje = mensajeAviso(regiones);
  try {
    await abrirEnlace(
      whatsapp ? enlaceWhatsApp(mensaje) : enlaceCorreo(mensaje),
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(mensajeDeError(e))));
    }
  }
}

/// Descarga (web) o comparte (celular) el Excel de documentos pendientes.
Future<void> exportarAlertasExcel(
  BuildContext context,
  List<AlertaDocumento> alertas,
) async {
  try {
    await exportarArchivo(
      bytes: excelSimple(
        hoja: 'Documentos',
        encabezados: encabezadosExcelAlertas,
        filas: filasExcelAlertas(alertas),
      ),
      nombre: 'documentos_pendientes_${hoyHonduras()}.xlsx',
      mime: mimeExcel,
      asunto: asuntoCorreoDocumentos,
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo exportar: ${mensajeDeError(e)}')),
      );
    }
  }
}

/// Botón "Exportar Excel" de documentos pendientes.
class BotonExportarAlertas extends StatelessWidget {
  final List<AlertaDocumento> alertas;

  const BotonExportarAlertas({super.key, required this.alertas});

  @override
  Widget build(BuildContext context) => FilledButton.tonalIcon(
    onPressed: alertas.isEmpty
        ? null
        : () => exportarAlertasExcel(context, alertas),
    icon: const Icon(Icons.download),
    label: const Text('Exportar Excel'),
  );
}

/// Menú "Avisar" con una opción por región (pantalla grande).
class MenuAvisarRegion extends StatelessWidget {
  final List<RegionPendientes> regiones;

  const MenuAvisarRegion({super.key, required this.regiones});

  @override
  Widget build(BuildContext context) => MenuAnchor(
    builder: (context, ctrl, _) => OutlinedButton.icon(
      onPressed: regiones.isEmpty
          ? null
          : () => ctrl.isOpen ? ctrl.close() : ctrl.open(),
      icon: const Icon(Icons.send),
      label: const Text('Avisar al jefe regional'),
    ),
    menuChildren: [
      for (final r in regiones)
        MenuItemButton(
          leadingIcon: const Icon(Icons.place_outlined),
          onPressed: () => mostrarOpcionesAviso(context, [r]),
          child: Text('${r.regionNombre} (${r.guardias.length})'),
        ),
    ],
  );
}

/// Mensaje centrado para listas vacías.
class MensajeVacio extends StatelessWidget {
  final IconData icono;
  final String texto;

  const MensajeVacio({super.key, required this.icono, required this.texto});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: Column(
        children: [
          Icon(icono, size: 48, color: tema.colorScheme.outline),
          const SizedBox(height: 12),
          Text(
            texto,
            textAlign: TextAlign.center,
            style: tema.textTheme.bodyLarge,
          ),
        ],
      ),
    );
  }
}
