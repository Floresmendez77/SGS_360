// lib/core/tabla.dart
// Tabla de escritorio reutilizable (Paso 17): encabezado fijo, orden por
// columna (clic en el título), búsqueda, filtros por columna y filas
// clicables. En el celular las pantallas siguen usando sus tarjetas.
// Paso 17b: la primera columna queda fija al desplazar a la derecha (nada
// se corta) y "Exportar Excel" / "Exportar PDF" sacan lo que se ve.
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:material_ui/material_ui.dart';

import 'errores.dart';
import 'excel_simple.dart';
import 'exportar.dart';
import 'pdf_tabla.dart';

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

  /// Sale en Excel y PDF (false para columnas de botones o fotos).
  final bool exportable;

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
    this.exportable = true,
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

/// Alto fijo de cada fila (permite la primera columna fija).
const altoFilaTabla = 56.0;
const altoEncabezadoTabla = 48.0;

/// Celdas para exportar: números como números (Excel), lo demás como texto.
List<List<Object?>> celdasExportar<T>(
  List<T> filas,
  List<ColumnaTabla<T>> columnas,
) => [
  for (final f in filas)
    [
      for (final c in columnas)
        if (c.exportable) _valorExportar(c, f),
    ],
];

Object? _valorExportar<T>(ColumnaTabla<T> c, T f) {
  final v = c.valor?.call(f);
  if (c.numerica && v is num) return v;
  return c.texto(f);
}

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

  /// Si se da, aparecen "Excel" y "PDF" que exportan lo que se ve (con la
  /// búsqueda, los filtros y el orden actuales). Es el nombre del archivo
  /// sin extensión.
  final String? exportarComo;

  /// Título y subtítulo del PDF (por defecto, el nombre del archivo).
  final String? tituloExportar;
  final String? subtituloExportar;

  /// La primera columna queda fija al desplazar a la derecha.
  final bool primeraFija;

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
    this.exportarComo,
    this.tituloExportar,
    this.subtituloExportar,
    this.primeraFija = true,
  });

  @override
  State<TablaDatos<T>> createState() => _TablaDatosState<T>();
}

class _TablaDatosState<T> extends State<TablaDatos<T>> {
  final _buscar = TextEditingController();
  // Un controlador por scroll (horizontal, vertical y columna fija); cada
  // Scrollbar usa el mismo controlador que su scroll. Se crean una sola vez.
  late final ScrollController _horizontal;
  late final ScrollController _vertical;
  late final ScrollController _verticalFija;
  final _filtros = <int, String>{};
  late int? _orden = widget.ordenInicial;
  late bool _asc = widget.ascendenteInicial;
  bool _exportando = false;

  @override
  void initState() {
    super.initState();
    _horizontal = ScrollController();
    _vertical = ScrollController();
    _verticalFija = ScrollController();
    _vertical.addListener(_sincronizar);
  }

  @override
  void dispose() {
    _vertical.removeListener(_sincronizar);
    _buscar.dispose();
    _horizontal.dispose();
    _vertical.dispose();
    _verticalFija.dispose();
    super.dispose();
  }

  void _sincronizar() {
    if (_vertical.hasClients && _verticalFija.hasClients) {
      final p = _verticalFija.position;
      _verticalFija.jumpTo(
        _vertical.offset.clamp(p.minScrollExtent, p.maxScrollExtent),
      );
    }
  }

  void _moverVertical(double delta) {
    if (!_vertical.hasClients) return;
    final p = _vertical.position;
    _vertical.jumpTo(
      (p.pixels + delta).clamp(p.minScrollExtent, p.maxScrollExtent),
    );
  }

  void _ordenar(int i) => setState(() {
    if (_orden == i) {
      _asc = !_asc;
    } else {
      _orden = i;
      _asc = true;
    }
  });

  List<T> get _visibles => procesarFilas(
    widget.filas,
    columnas: widget.columnas,
    buscar: _buscar.text,
    filtros: _filtros,
    ordenColumna: _orden,
    ascendente: _asc,
  );

  Future<void> _exportar({required bool excel}) async {
    final base = widget.exportarComo!;
    final cols = [
      for (final c in widget.columnas)
        if (c.exportable) c,
    ];
    final filas = _visibles;
    final encabezados = [for (final c in cols) c.titulo];
    final mensajero = ScaffoldMessenger.maybeOf(context);
    setState(() => _exportando = true);
    try {
      final nombre = '$base.${excel ? 'xlsx' : 'pdf'}';
      if (excel) {
        await exportarArchivo(
          bytes: excelSimple(
            hoja: _nombreHoja(widget.tituloExportar ?? base),
            encabezados: encabezados,
            filas: celdasExportar(filas, widget.columnas),
          ),
          nombre: nombre,
          mime: mimeExcel,
        );
      } else {
        final bytes = await pdfTabla(
          titulo: widget.tituloExportar ?? base,
          subtitulo: widget.subtituloExportar,
          encabezados: encabezados,
          filas: [
            for (final f in filas) [for (final c in cols) c.texto(f)],
          ],
          numericas: {
            for (var i = 0; i < cols.length; i++)
              if (cols[i].numerica) i,
          },
        );
        await exportarArchivo(bytes: bytes, nombre: nombre, mime: mimePdf);
      }
      final aviso = textoExportado(nombre);
      if (aviso.isNotEmpty) {
        mensajero?.showSnackBar(SnackBar(content: Text(aviso)));
      }
    } catch (e) {
      mensajero?.showSnackBar(SnackBar(content: Text(mensajeDeError(e))));
    } finally {
      if (mounted) setState(() => _exportando = false);
    }
  }

  static String _nombreHoja(String s) {
    final t = s.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ').trim();
    if (t.isEmpty) return 'Datos';
    return t.length > 31 ? t.substring(0, 31) : t;
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final cols = widget.columnas;
    final filas = _visibles;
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
        if (widget.exportarComo != null) ...[
          FilledButton.tonalIcon(
            onPressed: _exportando ? null : () => _exportar(excel: true),
            icon: const Icon(Icons.table_view),
            label: const Text('Exportar Excel'),
          ),
          FilledButton.tonalIcon(
            onPressed: _exportando ? null : () => _exportar(excel: false),
            icon: const Icon(Icons.picture_as_pdf),
            label: const Text('Exportar PDF'),
          ),
        ],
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
                itemExtent: altoFilaTabla,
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
                  child: filas.isEmpty
                      ? cuerpo
                      : Scrollbar(controller: _vertical, child: cuerpo),
                )
              else
                cuerpo,
            ],
          ),
        );
        Widget desplazable(double? alto) => Scrollbar(
          controller: _horizontal,
          notificationPredicate: (n) => n.depth == 0,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context)
                .copyWith(scrollbars: false),
            child: SingleChildScrollView(
              controller: _horizontal,
              scrollDirection: Axis.horizontal,
              child: alto == null
                  ? tabla
                  : SizedBox(height: alto, child: tabla),
            ),
          ),
        );
        // Ancho real de la primera columna (incluye el margen izquierdo).
        final sumaFlex = cols.fold<int>(0, (s, x) => s + x.flex);
        final anchoPrimera =
            16 + (ancho - 32) * (cols.isEmpty ? 0 : cols.first.flex) / sumaFlex;
        final fija = widget.primeraFija && acotada && filas.isNotEmpty;
        final contenido = Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: acotada
              ? LayoutBuilder(
                  builder: (_, c2) => Stack(
                    children: [
                      desplazable(c2.maxHeight),
                      if (fija)
                        ListenableBuilder(
                          listenable: _horizontal,
                          builder: (context, _) {
                            final mostrar =
                                _horizontal.hasClients &&
                                _horizontal.offset > 0.5;
                            if (!mostrar) return const SizedBox.shrink();
                            WidgetsBinding.instance.addPostFrameCallback(
                              (_) => _sincronizar(),
                            );
                            return Positioned(
                              left: 0,
                              top: 0,
                              bottom: 0,
                              width: anchoPrimera,
                              child: _columnaFija(context, filas),
                            );
                          },
                        ),
                    ],
                  ),
                )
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

  /// Copia de la primera columna que queda fija a la izquierda y se mueve
  /// en vertical junto con la tabla.
  Widget _columnaFija(BuildContext context, List<T> filas) {
    final tema = Theme.of(context);
    final c = widget.columnas.first;
    return Listener(
      onPointerSignal: (e) {
        if (e is PointerScrollEvent) _moverVertical(e.scrollDelta.dy);
      },
      child: GestureDetector(
        onVerticalDragUpdate: (d) => _moverVertical(-d.delta.dy),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tema.colorScheme.surfaceContainerLow,
            border: Border(
              right: BorderSide(color: tema.colorScheme.outlineVariant),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 6,
                offset: Offset(2, 0),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Material(
                color: tema.colorScheme.surfaceContainerHigh,
                child: SizedBox(
                  height: altoEncabezadoTabla,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 16),
                    child: _tituloColumna(tema, 0),
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  controller: _verticalFija,
                  primary: false,
                  physics: const NeverScrollableScrollPhysics(),
                  itemExtent: altoFilaTabla,
                  itemCount: filas.length,
                  itemBuilder: (context, i) => _marcoFila(
                    context,
                    filas[i],
                    i,
                    Padding(
                      padding: const EdgeInsets.only(left: 16),
                      child: _celdaDe(context, c, filas[i]),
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

  Widget _tituloColumna(ThemeData tema, int i) {
    final c = widget.columnas[i];
    return InkWell(
      onTap: c.ordenable ? () => _ordenar(i) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          mainAxisAlignment: c.numerica
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          children: [
            Flexible(
              child: Text(
                c.titulo,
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
    );
  }

  Widget _encabezado(ThemeData tema) {
    final cols = widget.columnas;
    return Material(
      color: tema.colorScheme.surfaceContainerHigh,
      child: SizedBox(
        height: altoEncabezadoTabla,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < cols.length; i++)
                Expanded(flex: cols[i].flex, child: _tituloColumna(tema, i)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _celdaDe(BuildContext context, ColumnaTabla<T> c, T f) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    child: Align(
      alignment: c.numerica ? Alignment.centerRight : Alignment.centerLeft,
      child:
          c.celda?.call(context, f) ??
          Text(
            c.texto(f),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
    ),
  );

  Widget _marcoFila(BuildContext context, T f, int i, Widget hijo) {
    final tema = Theme.of(context);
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
          child: hijo,
        ),
      ),
    );
  }

  Widget _fila(BuildContext context, T f, int i) => _marcoFila(
    context,
    f,
    i,
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (final c in widget.columnas)
            Expanded(flex: c.flex, child: _celdaDe(context, c, f)),
        ],
      ),
    ),
  );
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
