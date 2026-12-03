// lib/features/bajas/bajas_page.dart
// "Bajas" (administracion, gerencia, rrhh, jefe_operaciones y monitoreo):
// tarjetas por región (bajas_resumen) y lista (bajas_listar) con filtros de
// período (máximo 1 año), región y tipo. El detalle muestra motivo, días
// faltados y si fue reactivada.
// - "Reactivar" solo para rrhh y jefe_operaciones, en bajas no reactivadas.
// - "Revisar bajas" (revisar_bajas_automaticas) para rrhh, administracion,
//   jefe_operaciones y monitoreo.
// - "Exportar Excel" (en web se descarga). En pantalla grande, resumen en
//   tarjetas y tabla con orden, búsqueda y filtros (Paso 17).
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/excel_simple.dart';
import '../../core/exportar.dart';
import '../../core/fecha_honduras.dart';
import '../../core/responsivo.dart';
import '../../core/tabla.dart';
import '../../core/tema.dart';
import '../faltas/faltas_service.dart' show textoPeriodo;
import '../monitoreo/comunes.dart';
import '../reportes_ausencia/reportes_ausencia_widgets.dart'
    show ReglasBajaCard;
import 'bajas_service.dart';
import 'reactivar_guardia.dart';

enum _Periodo { mes, ultimos30, mesAnterior, rango }

class BajasPage extends StatefulWidget {
  final String rol;

  /// Sin AppBar (para ponerla dentro de una pestaña).
  final bool embebida;

  const BajasPage({super.key, required this.rol, this.embebida = false});

  @override
  State<BajasPage> createState() => _BajasPageState();
}

class _BajasPageState extends State<BajasPage> {
  final _servicio = const BajasService();
  late final String _hoy = hoyHonduras();

  _Periodo _periodo = _Periodo.mes;
  late String _desdeRango = sumarDias(_hoy, -30);
  late String _hastaRango = _hoy;
  String? _regionId;
  String? _tipo;

  List<ResumenBajasRegion> _resumen = [];
  List<Baja> _bajas = [];
  bool _cargando = true;
  bool _revisando = false;
  String? _error;

  bool get _reactiva => puedeReactivar(widget.rol);
  bool get _revisa => puedeRevisarBajas(widget.rol);

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  ({String desde, String hasta}) get _rango {
    switch (_periodo) {
      case _Periodo.mes:
        return mesEnCurso();
      case _Periodo.ultimos30:
        return (desde: sumarDias(_hoy, -29), hasta: _hoy);
      case _Periodo.mesAnterior:
        final inicioMes = '${_hoy.substring(0, 8)}01';
        final finAnterior = sumarDias(inicioMes, -1);
        return (desde: '${finAnterior.substring(0, 8)}01', hasta: finAnterior);
      case _Periodo.rango:
        return (desde: _desdeRango, hasta: _hastaRango);
    }
  }

  Future<void> _cargar() async {
    final r = _rango;
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final resumen = await _servicio.resumen(desde: r.desde, hasta: r.hasta);
      final bajas = await _servicio.listar(
        desde: r.desde,
        hasta: r.hasta,
        regionId: _regionId,
      );
      if (!mounted) return;
      setState(() {
        _resumen = resumen;
        _bajas = bajas;
      });
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _elegirRango() async {
    final hoy = DateTime.parse(_hoy);
    final r = await showDateRangePicker(
      context: context,
      firstDate: hoy.subtract(const Duration(days: 730)),
      lastDate: hoy,
      initialDateRange: DateTimeRange(
        start: DateTime.parse(_desdeRango),
        end: DateTime.parse(_hastaRango),
      ),
      helpText: 'Rango (máximo 1 año)',
    );
    if (r == null || !mounted) return;
    if (r.end.difference(r.start).inDays > 365) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El rango puede ser de máximo 1 año.')),
      );
      return;
    }
    setState(() {
      _periodo = _Periodo.rango;
      _desdeRango = textoDeFecha(r.start);
      _hastaRango = textoDeFecha(r.end);
    });
    await _cargar();
  }

  Future<void> _revisar() async {
    setState(() => _revisando = true);
    try {
      final n = await _servicio.revisar();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Revisar bajas'),
          content: Text(textoBajasRevisadas(n)),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Aceptar'),
            ),
          ],
        ),
      );
      if (mounted) await _cargar();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(mensajeDeError(e))));
      }
    } finally {
      if (mounted) setState(() => _revisando = false);
    }
  }

  Future<void> _reactivar(Baja b) async {
    final ok = await reactivarGuardia(
      context,
      guardiaId: b.guardiaId,
      nombre: b.nombre,
    );
    if (ok && mounted) await _cargar();
  }

  void _detalle(Baja b) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final tema = Theme.of(ctx);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(b.nombre, style: tema.textTheme.titleLarge),
                Text(
                  '${b.codigoCarnet.isEmpty ? '' : '${b.codigoCarnet} · '}'
                  '${b.puestoNombre} · ${b.regionNombre}',
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    _ChipTipoBaja(b.tipo),
                    if (b.reactivada)
                      Chip(
                        label: const Text('Reactivada'),
                        backgroundColor: ctx.estados.okFondo,
                        labelStyle: TextStyle(color: ctx.estados.okTexto),
                        side: BorderSide.none,
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text('Fecha de baja: ${fechaCorta(b.fecha)}'),
                const SizedBox(height: 4),
                Text('Motivo: ${b.motivo ?? b.motivoCorto}'),
                if (b.diasFaltados.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Días faltados', style: tema.textTheme.titleSmall),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final d in b.diasFaltados)
                        Chip(
                          label: Text(fechaCorta(d)),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  b.reactivada
                      ? 'El guardia fue reactivado.'
                      : 'El guardia no ha sido reactivado.',
                ),
                if (_reactiva && !b.reactivada) ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _reactivar(b);
                    },
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('Reactivar'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _exportar(List<Baja> l) async {
    final r = _rango;
    final nombre = 'bajas_${r.desde}_a_${r.hasta}.xlsx';
    try {
      await exportarArchivo(
        bytes: excelSimple(
          hoja: 'Bajas',
          encabezados: encabezadosExcelBajas,
          filas: filasExcelBajas(l),
        ),
        nombre: nombre,
        mime: mimeExcel,
        asunto: 'Bajas ${textoPeriodo(r.desde, r.hasta)}',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo exportar: ${mensajeDeError(e)}')),
        );
      }
    }
  }

  Widget _chipsPeriodo() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final p in _Periodo.values)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              label: Text(switch (p) {
                _Periodo.mes => 'Este mes',
                _Periodo.ultimos30 => 'Últimos 30 días',
                _Periodo.mesAnterior => 'Mes anterior',
                _Periodo.rango => 'Rango',
              }),
              selected: _periodo == p,
              onSelected: _cargando
                  ? null
                  : (_) {
                      if (p == _Periodo.rango) {
                        _elegirRango();
                      } else {
                        setState(() => _periodo = p);
                        _cargar();
                      }
                    },
            ),
          ),
      ],
    ),
  );

  Widget _botonRevisar() => OutlinedButton.icon(
    onPressed: _revisando || _cargando ? null : _revisar,
    icon: _revisando
        ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.manage_search),
    label: const Text('Revisar bajas'),
  );

  /// Pantalla grande: resumen en tarjetas y tabla.
  Widget _vistaTabla(BuildContext context) {
    final r = _rango;
    final total = totalResumenBajas(_resumen);
    return VistaTabla(
      arriba: [
        Row(
          children: [
            Expanded(child: _chipsPeriodo()),
            Text(
              'Período: ${textoPeriodo(r.desde, r.hasta)}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            IconButton(
              tooltip: 'Reglas de baja',
              icon: const Icon(Icons.info_outline),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  content: const SizedBox(
                    width: 560,
                    child: SingleChildScrollView(child: ReglasBajaCard()),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cerrar'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_cargando) const LinearProgressIndicator(),
        if (_error != null) CajaError(_error!, alReintentar: _cargar),
        if (_resumen.isNotEmpty)
          CuadriculaTarjetas(
            espacio: 8,
            children: [
              _TarjetaResumen(
                titulo: 'Todas las regiones',
                r: total,
                destacada: true,
              ),
              for (final x in _resumen)
                _TarjetaResumen(titulo: x.regionNombre, r: x),
            ],
          ),
        const SizedBox(height: 8),
      ],
      tabla: TablaDatos<Baja>(
        filas: filtrarBajas(_bajas),
        textoBuscar: 'Buscar guardia, puesto o motivo',
        vacio: 'No hay bajas en este período.',
        alTocar: _detalle,
        acciones: [
          if (_revisa) _botonRevisar(),
          FilledButton.tonalIcon(
            onPressed: _bajas.isEmpty
                ? null
                : () => _exportar(filtrarBajas(_bajas)),
            icon: const Icon(Icons.download),
            label: const Text('Exportar Excel'),
          ),
        ],
        columnas: [
          ColumnaTabla(
            titulo: 'Fecha',
            texto: (b) => fechaCorta(b.fecha),
            valor: (b) => b.fecha,
          ),
          ColumnaTabla(
            titulo: 'Guardia',
            ancho: 200,
            flex: 4,
            texto: (b) => b.nombre,
          ),
          ColumnaTabla(titulo: 'Carnet', texto: (b) => b.codigoCarnet),
          ColumnaTabla(
            titulo: 'Puesto',
            ancho: 160,
            flex: 3,
            filtrable: true,
            texto: (b) => b.puestoNombre,
          ),
          ColumnaTabla(
            titulo: 'Región',
            ancho: 140,
            filtrable: true,
            texto: (b) => b.regionNombre,
          ),
          ColumnaTabla(
            titulo: 'Tipo',
            ancho: 170,
            filtrable: true,
            texto: (b) => nombreTipoBaja(b.tipo),
            celda: (_, b) => _ChipTipoBaja(b.tipo),
          ),
          ColumnaTabla(
            titulo: 'Motivo',
            ancho: 180,
            flex: 3,
            texto: (b) => b.motivoCorto,
          ),
          ColumnaTabla(
            titulo: 'Reactivada',
            filtrable: true,
            texto: (b) => b.reactivada ? 'Sí' : 'No',
            celda: (ctx, b) => b.reactivada
                ? EtiquetaTabla(
                    'Sí',
                    fondo: ctx.estados.okFondo,
                    color: ctx.estados.okTexto,
                  )
                : _reactiva
                ? TextButton(
                    onPressed: () => _reactivar(b),
                    child: const Text('Reactivar'),
                  )
                : const Text('No'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (context.usaTablas) {
      final vista = _vistaTabla(context);
      if (widget.embebida) return vista;
      return Scaffold(
        appBar: AppBar(title: const Text('Bajas')),
        body: vista,
      );
    }
    final tema = Theme.of(context);
    final r = _rango;
    final visibles = filtrarBajas(_bajas, tipo: _tipo);
    final total = totalResumenBajas(_resumen);
    final cuerpo = RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          _chipsPeriodo(),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              'Período: ${textoPeriodo(r.desde, r.hasta)}',
              style: tema.textTheme.titleSmall,
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (_revisa) _botonRevisar(),
              OutlinedButton.icon(
                onPressed: visibles.isEmpty ? null : () => _exportar(visibles),
                icon: const Icon(Icons.download),
                label: const Text('Exportar Excel'),
              ),
            ],
          ),
          const ReglasBajaCard(),
          if (_cargando) const LinearProgressIndicator(),
          if (_error != null) CajaError(_error!, alReintentar: _cargar),
          if (_resumen.isNotEmpty) ...[
            _TarjetaResumen(
              titulo: 'Todas las regiones',
              r: total,
              destacada: true,
            ),
            SizedBox(
              height: 112,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final x in _resumen)
                    SizedBox(
                      width: 190,
                      child: _TarjetaResumen(titulo: x.regionNombre, r: x),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String?>(
                  key: ValueKey('region-${_resumen.length}-$_regionId'),
                  initialValue: _regionId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Región',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Todas')),
                    for (final x in _resumen)
                      if (x.regionId != null)
                        DropdownMenuItem(
                          value: x.regionId,
                          child: Text(x.regionNombre),
                        ),
                  ],
                  onChanged: _cargando
                      ? null
                      : (v) {
                          setState(() => _regionId = v);
                          _cargar();
                        },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final t in [null, ...tiposBaja])
                ChoiceChip(
                  label: Text(
                    t == null
                        ? 'Todas (${_bajas.length})'
                        : '${t == 'manual' ? 'Manuales' : 'Automáticas'} '
                              '(${_bajas.where((b) => b.tipo == t).length})',
                  ),
                  selected: _tipo == t,
                  onSelected: (_) => setState(() => _tipo = t),
                ),
            ],
          ),
          if (!_cargando && _error == null && visibles.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No hay bajas en este período.',
                textAlign: TextAlign.center,
              ),
            ),
          for (final b in visibles) _fila(context, b),
        ],
      ),
    );
    if (widget.embebida) return cuerpo;
    return Scaffold(
      appBar: AppBar(title: const Text('Bajas')),
      body: cuerpo,
    );
  }

  Widget _fila(BuildContext context, Baja b) {
    final tema = Theme.of(context);
    return Card(
      child: ListTile(
        onTap: () => _detalle(b),
        leading: Icon(
          b.automatica ? Icons.person_remove : Icons.person_off_outlined,
          color: b.reactivada ? context.estados.ok : context.estados.alerta,
        ),
        title: Text(b.nombre),
        subtitle: Text(
          '${fechaCorta(b.fecha)} · ${b.puestoNombre} · ${b.regionNombre}\n'
          '${b.motivoCorto}${b.reactivada ? ' · Reactivada' : ''}',
          style: tema.textTheme.bodySmall,
        ),
        isThreeLine: true,
        trailing: _reactiva && !b.reactivada
            ? TextButton(
                onPressed: () => _reactivar(b),
                child: const Text('Reactivar'),
              )
            : const Icon(Icons.chevron_right),
      ),
    );
  }
}

class _ChipTipoBaja extends StatelessWidget {
  final String tipo;

  const _ChipTipoBaja(this.tipo);

  @override
  Widget build(BuildContext context) {
    final est = context.estados;
    final auto = tipo == 'automatica_faltas';
    return Chip(
      label: Text(nombreTipoBaja(tipo)),
      backgroundColor: auto ? est.alertaFondo : est.neutroFondo,
      labelStyle: TextStyle(color: auto ? est.alertaTexto : est.neutroTexto),
      side: BorderSide.none,
    );
  }
}

class _TarjetaResumen extends StatelessWidget {
  final String titulo;
  final ResumenBajasRegion r;
  final bool destacada;

  const _TarjetaResumen({
    required this.titulo,
    required this.r,
    this.destacada = false,
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Card(
      color: destacada ? tema.colorScheme.primaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              titulo,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tema.textTheme.labelLarge,
            ),
            Text(
              '${r.total} ${r.total == 1 ? 'baja' : 'bajas'}',
              style: tema.textTheme.titleLarge,
            ),
            Text(
              'Automáticas ${r.automaticas} · Manuales ${r.manuales}\n'
              'Reactivadas ${r.reactivadas}',
              style: tema.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
