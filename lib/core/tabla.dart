// lib/core/tabla.dart
// Tabla de escritorio reutilizable (Paso 17): encabezado fijo, orden por
// columna (clic en el título), búsqueda, filtros por columna y filas
// clicables. En el celular las pantallas siguen usando sus tarjetas.
import 'package:material_ui/material_ui.dart';

/// Una columna de la tabla.
class ColumnaTabla<T> {
  final String titulo;

  /// Texto de la celda (también se usa para buscar y ordenar si no hay
  /// [valor]).
  final String Function(T fila) texto;

  /// Valor para ordenar (números, fechas "yyyy-MM-dd"...). Opcional.
  final Comparable<Object?>? Function(T fila)? valor;

  /// Celda personalizada (chips, íconos). Opcional.
  final Widget Function(BuildContext context, T fila)? celda;

  /// Ancho mínimo y peso relativo.
  final double ancho;
  final int flex;
  final bool numerica;
  final bool ordenable;

  /// Si es true, aparece un filtro desplegable con los valores de la columna.
  final bool filtrable;

  const ColumnaTabla({
    required this.titulo,
    required this.texto,
    this.valor,
    this.celda,
    this.ancho = 120,
    this.flex = 2,
    this.numerica = false,
    this.ordenable = true,
    this.filtrable = false,
  });

  Comparable<Object?> claveOrden(T fila) {
    final v = valor?.call(fila);
    if (v != null) return v;
    return texto(fila).toLowerCase();
  }
}

/// Estado puro de la tabla (orden, búsqueda y filtros) para poder probarlo.
List<T> procesarFilas<T>(
  List<T> filas, {
  required List<ColumnaTabla<T>> columnas,
  String buscar = '',
  Map<int, String> filtros = const {},
  int? ordenColumna,
  bool ascendente = true,
}) {
  final q = normalizarBusqueda(buscar);
  final r = [
    for (final f in filas)
      if ((q.isEmpty ||
              columnas.any(
                (c) => normalizarBusqueda(c.texto(f)).contains(q),
              )) &&
          filtros.entries.every((e) => columnas[e.key].texto(f) == e.value))
        f,
  ];
  if (ordenColumna != null) {
    final c = columnas[ordenColumna];
    r.sort((a, b) {
      final x = c.claveOrden(a), y = c.claveOrden(b);
      final cmp = Comparable.compare(x, y);
      return ascendente ? cmp : -cmp;
    });
  }
  return r;
}

String normalizarBusqueda(String s) => s
    .trim()
    .toLowerCase()
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll('ú', 'u')
    .replaceAll('ü', 'u')
    .replaceAll('ñ', 'n');

class TablaDatos<T> extends StatefulWidget {
  final List<T> filas;
  final List<ColumnaTabla<T>> columnas;
  final void Function(T fila)? alTocar;
  final bool buscador;
  final String textoBuscar;
  final int? ordenInicial;
  final bool ascendenteInicial;

  /// Botones o filtros extra a la derecha del buscador.
  final List<Widget> acciones;

  /// Texto cuando no hay filas.
  final String vacio;

  const TablaDatos({
    super.key,
    required this.filas,
    required this.columnas,
    this.alTocar,
    this.buscador = true,
    this.textoBuscar = 'Buscar…',
    this.ordenInicial,
    this.ascendenteInicial = true,
    this.acciones = const [],
    this.vacio = 'No hay datos.',
  });

  @override
  State<TablaDatos<T>> createState() => _TablaDatosState<T>();
}

class _TablaDatosState<T> extends State<TablaDatos<T>> {
  final _buscar = TextEditingController();
  final _horizontal = ScrollController();
  final _vertical = ScrollController();
  final _filtros = <int, String>{};
  late int? _orden = widget.ordenInicial;
  late bool _asc = widget.ascendenteInicial;

  @override
  void dispose() {
    _buscar.dispose();
    _horizontal.dispose();
    _vertical.dispose();
    super.dispose();
  }

  void _ordenar(int i) => setState(() {
    if (_orden == i) {
      _asc = !_asc;
    } else {
      _orden = i;
      _asc = true;
    }
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final cols = widget.columnas;
    final filas = procesarFilas(
      widget.filas,
      columnas: cols,
      buscar: _buscar.text,
      filtros: _filtros,
      ordenColumna: _orden,
      ascendente: _asc,
    );
    final filtrables = [
      for (var i = 0; i < cols.length; i++)
        if (cols[i].filtrable) i,
    ];
    final barra = Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (widget.buscador)
          SizedBox(
            width: 320,
            child: TextField(
              controller: _buscar,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                isDense: true,
                hintText: widget.textoBuscar,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _buscar.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Limpiar',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(_buscar.clear),
                      ),
              ),
            ),
          ),
        for (final i in filtrables) _filtro(i),
        ...widget.acciones,
        Text(
          filas.length == widget.filas.length
              ? '${filas.length} filas'
              : '${filas.length} de ${widget.filas.length} filas',
          style: tema.textTheme.bodySmall,
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, c) {
        final minimo = cols.fold<double>(0, (s, x) => s + x.ancho) + 32;
        final ancho = c.maxWidth.isFinite && c.maxWidth > minimo
            ? c.maxWidth
            : minimo;
        final acotada = c.maxHeight.isFinite;
        final cuerpo = filas.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(32),
                child: Center(child: Text(widget.vacio)),
              )
            : ListView.builder(
                controller: acotada ? _vertical : null,
                shrinkWrap: !acotada,
                physics: acotada ? null : const NeverScrollableScrollPhysics(),
                itemCount: filas.length,
                itemBuilder: (context, i) => _fila(context, filas[i], i),
              );
        final tabla = SizedBox(
          width: ancho,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: acotada ? MainAxisSize.max : MainAxisSize.min,
            children: [
              _encabezado(tema),
              if (acotada)
                Expanded(
                  child: Scrollbar(controller: _vertical, child: cuerpo),
                )
              else
                cuerpo,
            ],
          ),
        );
        Widget desplazable(double? alto) => Scrollbar(
          controller: _horizontal,
          notificationPredicate: (n) => n.depth == 0,
          child: SingleChildScrollView(
            controller: _horizontal,
            scrollDirection: Axis.horizontal,
            child: alto == null ? tabla : SizedBox(height: alto, child: tabla),
          ),
        );
        final contenido = Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: acotada
              ? LayoutBuilder(builder: (_, c2) => desplazable(c2.maxHeight))
              : desplazable(null),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: acotada ? MainAxisSize.max : MainAxisSize.min,
          children: [
            SizedBox(
              height: 56,
              child: Align(
                alignment: Alignment.centerLeft,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: barra,
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (acotada) Expanded(child: contenido) else contenido,
          ],
        );
      },
    );
  }

  Widget _filtro(int i) {
    final c = widget.columnas[i];
    final valores = {for (final f in widget.filas) c.texto(f)}.toList()..sort();
    return DropdownMenu<String?>(
      key: ValueKey('filtro-$i-${_filtros[i]}'),
      width: 200,
      label: Text(c.titulo),
      initialSelection: _filtros[i],
      requestFocusOnTap: false,
      inputDecorationTheme: const InputDecorationTheme(isDense: true),
      dropdownMenuEntries: [
        const DropdownMenuEntry<String?>(value: null, label: 'Todos'),
        for (final v in valores) DropdownMenuEntry<String?>(value: v, label: v),
      ],
      onSelected: (v) => setState(() {
        if (v == null) {
          _filtros.remove(i);
        } else {
          _filtros[i] = v;
        }
      }),
    );
  }

  Widget _encabezado(ThemeData tema) {
    final cols = widget.columnas;
    return Material(
      color: tema.colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            for (var i = 0; i < cols.length; i++)
              Expanded(
                flex: cols[i].flex,
                child: InkWell(
                  onTap: cols[i].ordenable ? () => _ordenar(i) : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 14,
                      horizontal: 6,
                    ),
                    child: Row(
                      mainAxisAlignment: cols[i].numerica
                          ? MainAxisAlignment.end
                          : MainAxisAlignment.start,
                      children: [
                        Flexible(
                          child: Text(
                            cols[i].titulo,
                            overflow: TextOverflow.ellipsis,
                            style: tema.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (_orden == i)
                          Icon(
                            _asc ? Icons.arrow_upward : Icons.arrow_downward,
                            size: 16,
                            semanticLabel: _asc ? 'ascendente' : 'descendente',
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _fila(BuildContext context, T f, int i) {
    final tema = Theme.of(context);
    final cols = widget.columnas;
    final toque = widget.alTocar;
    return Material(
      color: i.isOdd
          ? tema.colorScheme.surfaceContainerLowest.withValues(alpha: 0.5)
          : Colors.transparent,
      child: InkWell(
        onTap: toque == null ? null : () => toque(f),
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: tema.colorScheme.outlineVariant),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              for (final c in cols)
                Expanded(
                  flex: c.flex,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    child: Align(
                      alignment: c.numerica
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child:
                          c.celda?.call(context, f) ??
                          Text(
                            c.texto(f),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: tema.textTheme.bodyMedium,
                          ),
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

/// Etiqueta de color para celdas (estado). Siempre lleva texto, no solo
/// color.
class EtiquetaTabla extends StatelessWidget {
  final String texto;
  final Color fondo;
  final Color color;
  final IconData? icono;

  const EtiquetaTabla(
    this.texto, {
    super.key,
    required this.fondo,
    required this.color,
    this.icono,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: fondo,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icono != null) ...[
          Icon(icono, size: 14, color: color),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            texto,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

/// Contenido de una pestaña en pantalla grande: avisos arriba y la tabla
/// ocupando el resto.
class VistaTabla extends StatelessWidget {
  final List<Widget> arriba;
  final Widget? tabla;

  const VistaTabla({super.key, this.arriba = const [], this.tabla});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...arriba,
        if (tabla != null) Expanded(child: tabla!),
      ],
    ),
  );
}
