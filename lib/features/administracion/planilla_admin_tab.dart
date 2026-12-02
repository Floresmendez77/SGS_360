// lib/features/administracion/planilla_admin_tab.dart
// Pestaña "Planilla" de Administración: período (primera o segunda quincena
// con flechas de mes, o rango de máximo 31 días, como "Faltas del período")
// y región ("Todas" o una). Tabla tipo Excel con encabezado fijo y
// desplazamiento horizontal, agrupada por región y puesto (encabezados que
// se expanden y contraen, con subtotales) y total general.
// "Exportar Excel", "Exportar PDF" y "Cerrar planilla" (irreversible; los
// errores del servidor se muestran tal cual).
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/tema.dart';
import '../faltas/faltas_service.dart'
    show primeraQuincena, segundaQuincena, textoPeriodo, validarRango31;
import '../monitoreo/comunes.dart';
import '../rrhh/planilla_service.dart' show formatoLempiras;
import 'planilla_detalle_service.dart';
import 'planilla_exportar.dart';

enum _Modo { primera, segunda, rango }

const _meses = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', //
  'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];

// Anchos de las columnas (mismo orden que columnasPlanilla).
const _anchos = <double>[90, 200, 200, 90, 90, 90, 90, 105, 115, 115, 115];
final double _anchoTabla = _anchos.fold(0, (s, a) => s + a);

class PlanillaAdminTab extends StatefulWidget {
  /// Muestra "Cerrar planilla".
  final bool puedeCerrar;

  const PlanillaAdminTab({super.key, this.puedeCerrar = true});

  @override
  State<PlanillaAdminTab> createState() => _PlanillaAdminTabState();
}

class _PlanillaAdminTabState extends State<PlanillaAdminTab>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const PlanillaDetalleService();
  late final String _hoy = hoyHonduras();
  late final DateTime _h = DateTime.parse(_hoy);

  late _Modo _modo = _h.day <= 15 ? _Modo.primera : _Modo.segunda;
  late int _anio = _h.year;
  late int _mes = _h.month;
  late String _desdeRango = '${_hoy.substring(0, 8)}01';
  late String _hastaRango = _hoy;

  List<({String id, String nombre})> _regiones = [];
  String? _regionId;

  PlanillaAgrupada? _datos;
  String? _desde; // período consultado
  String? _hasta;
  final _cerrados = <String>{};
  bool _cargando = false;
  bool _ocupado = false;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _cargarRegiones();
    _cargar();
  }

  ({String desde, String hasta}) get _rango => switch (_modo) {
    _Modo.primera => primeraQuincena(_anio, _mes),
    _Modo.segunda => segundaQuincena(_anio, _mes),
    _Modo.rango => (desde: _desdeRango, hasta: _hastaRango),
  };

  String get _regionTexto => _regionId == null
      ? 'Todas'
      : _regiones
            .firstWhere(
              (r) => r.id == _regionId,
              orElse: () => (id: '', nombre: 'Región'),
            )
            .nombre;

  Future<void> _cargarRegiones() async {
    try {
      final r = await _servicio.regiones();
      if (mounted) setState(() => _regiones = r);
    } catch (_) {
      // Si no se pueden leer, se usan las regiones que vengan en la planilla.
    }
  }

  Future<void> _cargar() async {
    final r = _rango;
    final error = validarRango31(r.desde, r.hasta);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final filas = await _servicio.detalle(
        desde: r.desde,
        hasta: r.hasta,
        regionId: _regionId,
      );
      if (!mounted) return;
      final agrupada = agruparPlanilla(filas);
      setState(() {
        _datos = agrupada;
        _desde = r.desde;
        _hasta = r.hasta;
        if (_regiones.isEmpty && _regionId == null) {
          _regiones = [
            for (final g in agrupada.regiones)
              if (g.regionId != null) (id: g.regionId!, nombre: g.nombre),
          ];
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _moverMes(int delta) {
    var m = _mes + delta, a = _anio;
    if (m < 1) {
      m = 12;
      a--;
    } else if (m > 12) {
      m = 1;
      a++;
    }
    if (a > _h.year || (a == _h.year && m > _h.month)) return;
    setState(() {
      _mes = m;
      _anio = a;
    });
    _cargar();
  }

  Future<void> _elegirRango() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: _h.subtract(const Duration(days: 400)),
      lastDate: _h.add(const Duration(days: 31)),
      initialDateRange: DateTimeRange(
        start: DateTime.parse(_desdeRango),
        end: DateTime.parse(_hastaRango),
      ),
      helpText: 'Rango (máximo 31 días)',
    );
    if (r == null || !mounted) return;
    final desde = textoDeFecha(r.start), hasta = textoDeFecha(r.end);
    final error = validarRango31(desde, hasta);
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    setState(() {
      _desdeRango = desde;
      _hastaRango = hasta;
    });
    await _cargar();
  }

  String get _nombreBase {
    final region = _regionId == null
        ? 'todas'
        : _regionTexto.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    return 'planilla_${_desde}_a_${_hasta}_$region';
  }

  Future<void> _compartir(List<int> bytes, String nombre, String mime) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
            mimeType: mime,
            name: nombre,
          ),
        ],
        fileNameOverrides: [nombre],
        subject: 'Planilla ${textoPeriodo(_desde!, _hasta!)} · $_regionTexto',
      ),
    );
  }

  Future<void> _exportar({required bool excel}) async {
    final d = _datos;
    if (d == null || _desde == null) return;
    setState(() => _ocupado = true);
    try {
      if (excel) {
        await _compartir(
          excelPlanilla(d),
          '$_nombreBase.xlsx',
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        );
      } else {
        final bytes = await pdfPlanilla(
          desde: _desde!,
          hasta: _hasta!,
          region: _regionTexto,
          p: d,
        );
        await _compartir(bytes, '$_nombreBase.pdf', 'application/pdf');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo exportar: ${mensajeDeError(e)}')),
        );
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _cerrarPlanilla() async {
    final desde = _desde, hasta = _hasta;
    if (desde == null || hasta == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.lock_outline),
        title: const Text('Cerrar planilla'),
        content: Text(
          'Se cerrará la planilla del ${textoPeriodo(desde, hasta)} para '
          'todas las regiones.\n\nUna vez cerrada YA NO SE PUEDE REABRIR. '
          'Revisa que no haya guardias sin salario ni tardanzas sin resolver.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cerrar planilla'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _ocupado = true);
    String titulo, mensaje;
    try {
      await _servicio.cerrar(desde, hasta);
      titulo = 'Planilla cerrada';
      mensaje = 'La planilla del ${textoPeriodo(desde, hasta)} quedó cerrada.';
    } catch (e) {
      titulo = 'No se pudo cerrar';
      mensaje = mensajeDeError(e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo),
        content: Text(mensaje),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Aceptar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final tema = Theme.of(context);
    final listo = _datos != null && !_cargando && _error == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<_Modo>(
                segments: const [
                  ButtonSegment(
                    value: _Modo.primera,
                    label: Text('1.ª quincena'),
                  ),
                  ButtonSegment(
                    value: _Modo.segunda,
                    label: Text('2.ª quincena'),
                  ),
                  ButtonSegment(value: _Modo.rango, label: Text('Rango')),
                ],
                selected: {_modo},
                onSelectionChanged: _cargando
                    ? null
                    : (s) {
                        setState(() => _modo = s.first);
                        _cargar();
                      },
              ),
              if (_modo == _Modo.rango)
                OutlinedButton.icon(
                  onPressed: _cargando ? null : _elegirRango,
                  icon: const Icon(Icons.date_range),
                  label: Text(textoPeriodo(_desdeRango, _hastaRango)),
                )
              else
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Mes anterior',
                      onPressed: _cargando ? null : () => _moverMes(-1),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: Text(
                        '${_meses[_mes - 1]} $_anio · '
                        '${textoPeriodo(_rango.desde, _rango.hasta)}',
                        textAlign: TextAlign.center,
                        style: tema.textTheme.titleSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Mes siguiente',
                      onPressed:
                          _cargando || (_anio == _h.year && _mes == _h.month)
                          ? null
                          : () => _moverMes(1),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              DropdownButtonFormField<String?>(
                key: ValueKey('reg-${_regiones.length}'),
                initialValue: _regionId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Región',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Todas')),
                  for (final r in _regiones)
                    DropdownMenuItem(value: r.id, child: Text(r.nombre)),
                ],
                onChanged: _cargando
                    ? null
                    : (v) {
                        setState(() => _regionId = v);
                        _cargar();
                      },
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: listo && !_ocupado
                        ? () => _exportar(excel: true)
                        : null,
                    icon: const Icon(Icons.table_view),
                    label: const Text('Exportar Excel'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: listo && !_ocupado
                        ? () => _exportar(excel: false)
                        : null,
                    icon: const Icon(Icons.picture_as_pdf),
                    label: const Text('Exportar PDF'),
                  ),
                  if (widget.puedeCerrar)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: tema.colorScheme.error,
                      ),
                      onPressed: listo && !_ocupado ? _cerrarPlanilla : null,
                      icon: const Icon(Icons.lock_outline),
                      label: const Text('Cerrar planilla'),
                    ),
                ],
              ),
              if (_cargando || _ocupado) const LinearProgressIndicator(),
              if (_error != null) CajaError(_error!, alReintentar: _cargar),
            ],
          ),
        ),
        Expanded(child: _tabla(context)),
      ],
    );
  }

  // ---------- Tabla ----------

  Widget _tabla(BuildContext context) {
    final d = _datos;
    if (d == null) return const SizedBox.shrink();
    if (d.vacia) {
      return const Center(child: Text('No hay guardias en este período.'));
    }
    final items = _items(d);
    return Scrollbar(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: _anchoTabla,
          child: Column(
            children: [
              _encabezado(context),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: items.length,
                  itemBuilder: (context, i) => items[i](context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget Function(BuildContext)> _items(PlanillaAgrupada d) => [
    for (final r in d.regiones) ...[
      (c) => _filaGrupo(
        c,
        clave: r.clave,
        texto: r.nombre,
        t: r.totales,
        nivel: 0,
      ),
      if (!_cerrados.contains(r.clave))
        for (final p in r.puestos) ...[
          (c) => _filaGrupo(
            c,
            clave: p.clave,
            texto: p.nombre,
            t: p.totales,
            nivel: 1,
          ),
          if (!_cerrados.contains(p.clave)) ...[
            for (final f in p.filas) (c) => _filaGuardia(c, f),
            (c) => _filaTotal(c, 'Subtotal ${p.nombre}', p.totales, 1),
          ],
        ],
      (c) => _filaTotal(c, 'Total ${r.nombre}', r.totales, 0),
    ],
    (c) => _filaTotal(c, 'Total general', d.total, -1),
  ];

  Widget _celda(Widget hijo, int col, {bool derecha = false}) => Container(
    width: _anchos[col],
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
    alignment: derecha ? Alignment.centerRight : Alignment.centerLeft,
    child: hijo,
  );

  Widget _encabezado(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Container(
      color: esquema.primary,
      child: Row(
        children: [
          for (var i = 0; i < columnasPlanilla.length; i++)
            _celda(
              Text(
                columnasPlanilla[i],
                style: TextStyle(
                  color: esquema.onPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
              i,
              derecha: i >= 3,
            ),
        ],
      ),
    );
  }

  Widget _filaGrupo(
    BuildContext context, {
    required String clave,
    required String texto,
    required TotalesPlanillaDetalle t,
    required int nivel,
  }) {
    final esquema = Theme.of(context).colorScheme;
    final cerrado = _cerrados.contains(clave);
    return Material(
      color: nivel == 0
          ? esquema.primaryContainer
          : esquema.surfaceContainerHigh,
      child: InkWell(
        onTap: () => setState(() {
          if (!_cerrados.remove(clave)) _cerrados.add(clave);
        }),
        child: Padding(
          padding: EdgeInsets.fromLTRB(8.0 + nivel * 16, 8, 8, 8),
          child: Row(
            children: [
              Icon(cerrado ? Icons.chevron_right : Icons.expand_more, size: 20),
              const SizedBox(width: 4),
              Text(
                '${nivel == 0 ? 'Región' : 'Puesto'}: $texto',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: nivel == 0 ? esquema.onPrimaryContainer : null,
                ),
              ),
              const SizedBox(width: 16),
              Flexible(
                child: Text(
                  '${textoGuardias(t.guardias)} · Días a pagar ${t.diasAPagar} · '
                  'Neto ${formatoLempiras(t.neto)}',
                  style: TextStyle(
                    color: nivel == 0 ? esquema.onPrimaryContainer : null,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filaGuardia(BuildContext context, FilaPlanilla f) {
    final est = context.estados;
    final esquema = Theme.of(context).colorScheme;
    final sinSalario = f.sinSalario || f.salarioDiario == null;
    return Container(
      decoration: BoxDecoration(
        color: f.deBaja ? est.alertaFondo.withValues(alpha: 0.45) : null,
        border: Border(bottom: BorderSide(color: esquema.outlineVariant)),
      ),
      child: Row(
        children: [
          _celda(Text(f.codigoCarnet), 0),
          _celda(Text(f.nombre), 1),
          _celda(_estado(context, f), 2),
          _celda(Text('${f.diasProgramados}'), 3, derecha: true),
          _celda(Text('${f.diasJustificados}'), 4, derecha: true),
          _celda(Text('${f.diasDescuento}'), 5, derecha: true),
          _celda(
            Text(
              '${f.diasAPagar}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            6,
            derecha: true,
          ),
          _celda(
            Text(
              sinSalario ? 'Sin salario' : formatoLempiras(f.salarioDiario!),
              style: sinSalario
                  ? TextStyle(color: est.alerta, fontWeight: FontWeight.bold)
                  : null,
            ),
            7,
            derecha: true,
          ),
          _celda(Text(formatoLempiras(f.bruto)), 8, derecha: true),
          _celda(Text(formatoLempiras(f.descuento)), 9, derecha: true),
          _celda(
            Text(
              formatoLempiras(f.neto),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            10,
            derecha: true,
          ),
        ],
      ),
    );
  }

  Widget _estado(BuildContext context, FilaPlanilla f) {
    final est = context.estados;
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: f.deBaja ? est.alertaFondo : est.okFondo,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        f.deBaja ? 'Baja' : 'Activo',
        style: TextStyle(
          color: f.deBaja ? est.alertaTexto : est.okTexto,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    if (!f.deBaja) return chip;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        chip,
        Text(
          [
            if (f.pagarHasta.isNotEmpty) f.pagarHasta,
            f.motivoCorto,
          ].join(' · '),
          style: const TextStyle(fontSize: 11),
        ),
      ],
    );
  }

  Widget _filaTotal(
    BuildContext context,
    String texto,
    TotalesPlanillaDetalle t,
    int nivel,
  ) {
    final esquema = Theme.of(context).colorScheme;
    const negrita = TextStyle(fontWeight: FontWeight.bold);
    final color = switch (nivel) {
      -1 => esquema.primaryContainer,
      0 => esquema.secondaryContainer,
      _ => esquema.surfaceContainerHighest,
    };
    return Container(
      color: color,
      child: Row(
        children: [
          _celda(const SizedBox.shrink(), 0),
          _celda(Text(texto, style: negrita), 1),
          _celda(Text(textoGuardias(t.guardias), style: negrita), 2),
          _celda(
            Text('${t.diasProgramados}', style: negrita),
            3,
            derecha: true,
          ),
          _celda(
            Text('${t.diasJustificados}', style: negrita),
            4,
            derecha: true,
          ),
          _celda(Text('${t.diasDescuento}', style: negrita), 5, derecha: true),
          _celda(Text('${t.diasAPagar}', style: negrita), 6, derecha: true),
          _celda(
            t.sinSalario > 0
                ? Text(
                    '${t.sinSalario} sin salario',
                    style: TextStyle(
                      color: context.estados.alerta,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  )
                : const SizedBox.shrink(),
            7,
            derecha: true,
          ),
          _celda(
            Text(formatoLempiras(t.bruto), style: negrita),
            8,
            derecha: true,
          ),
          _celda(
            Text(formatoLempiras(t.descuento), style: negrita),
            9,
            derecha: true,
          ),
          _celda(
            Text(formatoLempiras(t.neto), style: negrita),
            10,
            derecha: true,
          ),
        ],
      ),
    );
  }
}
