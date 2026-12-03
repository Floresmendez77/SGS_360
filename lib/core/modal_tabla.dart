// lib/core/modal_tabla.dart
// Modales grandes reutilizables (Paso 17b):
// - Escritorio y tableta: diálogo de hasta 1200 px de ancho y 85 % del alto
//   de la pantalla. Celular: pantalla completa.
// - Cabecera con título, subtítulo, acciones y botón Cerrar (Escape también
//   cierra).
// - mostrarModalTabla: el modal con una TablaDatos (buscador, filtros por
//   columna, orden, scroll con primera columna fija y Exportar Excel/PDF de
//   lo que se ve).
import 'package:material_ui/material_ui.dart';

import 'responsivo.dart';
import 'tabla.dart';

const anchoMaximoModal = 1200.0;
const altoModal = 0.85;

/// Tamaño del modal para una pantalla: null = pantalla completa (celular).
Size? tamanoModal(Size pantalla) {
  if (tamanoPara(pantalla.width) == TamanoPantalla.movil) return null;
  final ancho = pantalla.width - 48;
  return Size(
    ancho > anchoMaximoModal ? anchoMaximoModal : ancho,
    pantalla.height * altoModal,
  );
}

Future<T?> mostrarModalGrande<T>(
  BuildContext context, {
  required String titulo,
  String? subtitulo,
  List<Widget> acciones = const [],
  required WidgetBuilder builder,
}) => showDialog<T>(
  context: context,
  builder: (ctx) {
    final contenido = MarcoModal(
      titulo: titulo,
      subtitulo: subtitulo,
      acciones: acciones,
      child: Builder(builder: builder),
    );
    final tam = tamanoModal(MediaQuery.sizeOf(ctx));
    if (tam == null) return Dialog.fullscreen(child: contenido);
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(width: tam.width, height: tam.height, child: contenido),
    );
  },
);

/// Cabecera y cuerpo de un modal grande.
class MarcoModal extends StatelessWidget {
  final String titulo;
  final String? subtitulo;
  final List<Widget> acciones;
  final Widget child;

  const MarcoModal({
    super.key,
    required this.titulo,
    this.subtitulo,
    this.acciones = const [],
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Material(
      color: tema.colorScheme.surface,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          titulo,
                          style: tema.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (subtitulo != null && subtitulo!.isNotEmpty)
                          Text(
                            subtitulo!,
                            style: tema.textTheme.bodyMedium?.copyWith(
                              color: tema.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  ...acciones,
                  IconButton(
                    tooltip: 'Cerrar',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

/// Modal con una tabla ordenable y exportable.
Future<void> mostrarModalTabla<T>(
  BuildContext context, {
  required String titulo,
  String? subtitulo,
  required List<T> filas,
  required List<ColumnaTabla<T>> columnas,
  void Function(T fila)? alTocar,
  String? exportarComo,
  List<Widget> arriba = const [],
  int? ordenInicial,
  bool ascendenteInicial = true,
  String textoBuscar = 'Buscar…',
  String vacio = 'No hay datos en este período.',
}) => mostrarModalGrande<void>(
  context,
  titulo: titulo,
  subtitulo: subtitulo,
  builder: (_) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...arriba,
        Expanded(
          child: TablaDatos<T>(
            filas: filas,
            columnas: columnas,
            alTocar: alTocar,
            exportarComo: exportarComo,
            tituloExportar: titulo,
            subtituloExportar: subtitulo,
            ordenInicial: ordenInicial,
            ascendenteInicial: ascendenteInicial,
            textoBuscar: textoBuscar,
            vacio: vacio,
          ),
        ),
      ],
    ),
  ),
);
