// lib/core/responsivo.dart
// Tamaños de pantalla y piezas de diseño responsivo (Paso 17).
// - móvil: menos de 700 px  → la navegación y las tarjetas de siempre.
// - tableta: 700 a 1100 px  → tablas y cuadrículas de 2 columnas.
// - escritorio: más de 1100 → menú lateral fijo, tablas y 3–4 columnas.
// En web la página usa todo el ancho de la ventana (Paso 17b, parte C);
// solo los formularios se limitan a 720 px.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Sin tope: la página ocupa todo el ancho (Paso 17b).
const anchoMaximoPagina = double.infinity;
const anchoMaximoFormulario = 720.0;
const limiteTableta = 700.0;
const limiteEscritorio = 1100.0;

enum TamanoPantalla { movil, tableta, escritorio }

TamanoPantalla tamanoPara(double ancho) {
  if (ancho < limiteTableta) return TamanoPantalla.movil;
  if (ancho <= limiteEscritorio) return TamanoPantalla.tableta;
  return TamanoPantalla.escritorio;
}

/// Columnas de una cuadrícula de tarjetas para un ancho disponible.
int columnasPara(double ancho) {
  if (ancho < limiteTableta) return 1;
  if (ancho <= limiteEscritorio) return 2;
  if (ancho < 1300) return 3;
  return 4;
}

extension ResponsivoContexto on BuildContext {
  /// Ancho efectivo de la página.
  double get anchoPagina {
    final w = MediaQuery.sizeOf(this).width;
    return w > anchoMaximoPagina ? anchoMaximoPagina : w;
  }

  TamanoPantalla get tamano => tamanoPara(anchoPagina);
  bool get esMovil => tamano == TamanoPantalla.movil;
  bool get esEscritorio => tamano == TamanoPantalla.escritorio;

  /// Tablas en tableta y escritorio; tarjetas en móvil.
  bool get usaTablas => !esMovil;
}

/// Marco de la app (MaterialApp.builder). Con [anchoMaximoPagina] infinito
/// deja pasar todo el ancho; si se fija un tope, centra la página.
class MarcoPagina extends StatelessWidget {
  final Widget child;

  const MarcoPagina({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (!anchoMaximoPagina.isFinite || mq.size.width <= anchoMaximoPagina) {
      return child;
    }
    final esquema = Theme.of(context).colorScheme;
    return ColoredBox(
      color: esquema.surfaceContainerHighest,
      child: Center(
        child: SizedBox(
          width: anchoMaximoPagina,
          child: MediaQuery(
            data: mq.copyWith(size: Size(anchoMaximoPagina, mq.size.height)),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Formulario de ancho limitado (máx. 720 px), centrado.
class AnchoFormulario extends StatelessWidget {
  final Widget child;
  final double maximo;

  const AnchoFormulario({
    super.key,
    required this.child,
    this.maximo = anchoMaximoFormulario,
  });

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maximo),
      child: child,
    ),
  );
}

/// Cuadrícula de tarjetas: 1 columna en móvil, 2 en tableta, 3–4 en
/// escritorio. Cada tarjeta conserva su alto natural.
class CuadriculaTarjetas extends StatelessWidget {
  final List<Widget> children;
  final double espacio;
  final int? maxColumnas;

  const CuadriculaTarjetas({
    super.key,
    required this.children,
    this.espacio = 12,
    this.maxColumnas,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        var cols = columnasPara(c.maxWidth);
        if (maxColumnas != null && cols > maxColumnas!) cols = maxColumnas!;
        if (cols <= 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          );
        }
        final ancho = (c.maxWidth - espacio * (cols - 1)) / cols;
        return Wrap(
          spacing: espacio,
          runSpacing: espacio,
          children: [
            for (final h in children) SizedBox(width: ancho, child: h),
          ],
        );
      },
    );
  }
}

/// Muestra un formulario: en pantalla grande como diálogo de máx. 720 px
/// (Escape lo cierra); en el celular como hoja inferior, igual que antes.
Future<T?> mostrarFormulario<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  if (context.esMovil) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      builder: builder,
    );
  }
  return showDialog<T>(
    context: context,
    builder: (ctx) => Dialog(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: anchoMaximoFormulario),
        child: Padding(
          padding: const EdgeInsets.only(top: 20),
          child: builder(ctx),
        ),
      ),
    ),
  );
}

/// Atajos de teclado para formularios: Ctrl+Enter (o Enter fuera de un
/// campo de texto de varias líneas) guarda. Escape ya cierra los diálogos.
class AtajosFormulario extends StatelessWidget {
  final VoidCallback? alGuardar;
  final Widget child;

  const AtajosFormulario({
    super.key,
    required this.alGuardar,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final guardar = alGuardar;
    if (guardar == null) return child;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, control: true): guardar,
        const SingleActivator(LogicalKeyboardKey.numpadEnter, control: true):
            guardar,
      },
      child: FocusTraversalGroup(child: child),
    );
  }
}

extension CursorDeMano on Widget {
  /// Cursor de mano al pasar el mouse (para GestureDetector clicables).
  Widget conCursorDeMano() =>
      MouseRegion(cursor: SystemMouseCursors.click, child: this);
}
