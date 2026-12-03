// lib/features/faltas/faltas_periodo_page.dart
// "Faltas del período" (Gerencia y RRHH; también jefe_operaciones):
// primera quincena (1 al 15), segunda quincena (16 al último día) de un mes,
// o rango personalizado de máximo 31 días. Lista de guardias con días de
// descuento, "Exportar PDF" y "Compartir texto".
// Un período que llega hasta días futuros se corta en hoy.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/exportar.dart';
import '../../core/fecha_honduras.dart';
import '../../core/responsivo.dart';
import '../../core/tabla.dart';
import '../../core/tema.dart';
import '../monitoreo/comunes.dart';
import 'faltas_pdf.dart';
import 'faltas_service.dart';

enum _Modo { primera, segunda, personalizado }

const _meses = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

class FaltasPeriodoPage extends StatefulWidget {
  const FaltasPeriodoPage({super.key});

  @override
  State<FaltasPeriodoPage> createState() => _FaltasPeriodoPageState();
}

class _FaltasPeriodoPageState extends State<FaltasPeriodoPage> {
  final _servicio = const FaltasService();
  late final String _hoy = hoyHonduras();
  late final DateTime _h = DateTime.parse(_hoy);

  late _Modo _modo = _h.day <= 15 ? _Modo.primera : _Modo.segunda;
  late int _anio = _h.year;
  late int _mes = _h.month;
  late String _desdePers = '${_hoy.substring(0, 8)}01';
  late String _hastaPers = _hoy;

  List<FaltaPeriodo> _lista = [];
  bool _cargando = false;
  bool _exportando = false;
  String? _error;
  String? _aviso; // período sin días pasados

  // Período consultado (para PDF y texto).
  String? _desde;
  String? _hasta;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  ({String desde, String hasta}) get _rango => switch (_modo) {
    _Modo.primera => primeraQuincena(_anio, _mes),
    _Modo.segunda => segundaQuincena(_anio, _mes),
    _Modo.personalizado => (desde: _desdePers, hasta: _hastaPers),
  };

  Future<void> _cargar() async {
    final r = _rango;
    final hasta = r.hasta.compareTo(_hoy) > 0 ? _hoy : r.hasta;
    if (r.desde.compareTo(_hoy) > 0) {
      setState(() {
        _aviso = 'Ese período todavía no empieza.';
        _lista = [];
        _error = null;
        _desde = null;
      });
      return;
    }
    final error = validarRango31(r.desde, hasta);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _cargando = true;
      _error = null;
      _aviso = null;
    });
    try {
      final l = await _servicio.faltasPeriodo(r.desde, hasta);
      if (!mounted) return;
      setState(() {
        _lista = l;
        _desde = r.desde;
        _hasta = hasta;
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
    // No pasar del mes actual.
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
      lastDate: _h,
      initialDateRange: DateTimeRange(
        start: DateTime.parse(_desdePers),
        end: DateTime.parse(_hastaPers),
      ),
      helpText: 'Rango (máximo $maxDiasFaltasPeriodo días)',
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
      _desdePers = desde;
      _hastaPers = hasta;
    });
    await _cargar();
  }

  Future<void> _exportarPdf() async {
    final desde = _desde, hasta = _hasta;
    if (desde == null || hasta == null) return;
    setState(() => _exportando = true);
    try {
      final bytes = await pdfFaltasPeriodo(
        desde: desde,
        hasta: hasta,
        lista: _lista,
      );
      final nombre = 'faltas_${desde}_a_$hasta.pdf';
      await exportarArchivo(
        bytes: bytes,
        nombre: nombre,
        mime: mimePdf,
        asunto: 'Faltas del período ${textoPeriodo(desde, hasta)}',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo exportar: ${mensajeDeError(e)}')),
        );
      }
    } finally {
      if (mounted) setState(() => _exportando = false);
    }
  }

  Future<void> _compartirTexto() async {
    final desde = _desde, hasta = _hasta;
    if (desde == null || hasta == null) return;
    try {
      await compartirTexto(textoCompartirFaltas(desde, hasta, _lista));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(mensajeDeError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final listo = _desde != null && !_cargando && _error == null;
    final controles = <Widget>[
      SizedBox(
        width: double.infinity,
        child: SegmentedButton<_Modo>(
          segments: const [
            ButtonSegment(
              value: _Modo.primera,
              label: Text('Primera quincena'),
            ),
            ButtonSegment(
              value: _Modo.segunda,
              label: Text('Segunda quincena'),
            ),
            ButtonSegment(value: _Modo.personalizado, label: Text('Rango')),
          ],
          selected: {_modo},
          onSelectionChanged: _cargando
              ? null
              : (s) {
                  setState(() => _modo = s.first);
                  _cargar();
                },
        ),
      ),
      const SizedBox(height: 8),
      if (_modo == _Modo.personalizado)
        OutlinedButton.icon(
          onPressed: _cargando ? null : _elegirRango,
          icon: const Icon(Icons.date_range),
          label: Text(textoPeriodo(_desdePers, _hastaPers)),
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
              onPressed: _cargando || (_anio == _h.year && _mes == _h.month)
                  ? null
                  : () => _moverMes(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      if (_desde != null && _hasta != null && _hasta != _rango.hasta)
        Padding(
          padding: const EdgeInsets.all(4),
          child: Text(
            'Se consulta hasta hoy: ${textoPeriodo(_desde!, _hasta!)}.',
            style: tema.textTheme.bodySmall,
          ),
        ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: listo && !_exportando ? _exportarPdf : null,
              icon: _exportando
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.picture_as_pdf),
              label: const Text('Exportar PDF'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: listo ? _compartirTexto : null,
              icon: const Icon(Icons.share),
              label: const Text('Compartir texto'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      if (_cargando) const LinearProgressIndicator(),
      if (_error != null) CajaError(_error!, alReintentar: _cargar),
      if (_aviso != null)
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(_aviso!, textAlign: TextAlign.center),
        ),
    ];
    if (context.usaTablas) {
      return Scaffold(
        appBar: AppBar(title: const Text('Faltas del período')),
        body: VistaTabla(
          arriba: [
            AnchoFormulario(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: controles,
              ),
            ),
            const SizedBox(height: 8),
          ],
          tabla: listo && _aviso == null
              ? TablaDatos<FaltaPeriodo>(
                  filas: _lista,
                  textoBuscar: 'Buscar guardia, carnet o puesto',
                  ordenInicial: 7,
                  ascendenteInicial: false,
                  vacio:
                      'Ningún guardia tiene días de descuento en este período.',
                  columnas: [
                    ColumnaTabla(
                      titulo: 'Guardia',
                      ancho: 200,
                      flex: 4,
                      texto: (f) => f.nombre,
                    ),
                    ColumnaTabla(
                      titulo: 'Carnet',
                      texto: (f) => f.codigoCarnet.isEmpty
                          ? 'Sin carnet'
                          : f.codigoCarnet,
                    ),
                    ColumnaTabla(
                      titulo: 'Puesto',
                      ancho: 160,
                      flex: 3,
                      filtrable: true,
                      texto: (f) => f.puestoNombre,
                    ),
                    ColumnaTabla(
                      titulo: 'Programados',
                      numerica: true,
                      texto: (f) => '${f.diasProgramados}',
                      valor: (f) => f.diasProgramados,
                    ),
                    ColumnaTabla(
                      titulo: 'Ausencias',
                      numerica: true,
                      texto: (f) => '${f.ausencias}',
                      valor: (f) => f.ausencias,
                    ),
                    ColumnaTabla(
                      titulo: 'Salidas antes',
                      numerica: true,
                      texto: (f) => '${f.salidasAnticipadas}',
                      valor: (f) => f.salidasAnticipadas,
                    ),
                    ColumnaTabla(
                      titulo: 'Tardanzas',
                      numerica: true,
                      texto: (f) => '${f.tardanzasNoCompensadas}',
                      valor: (f) => f.tardanzasNoCompensadas,
                    ),
                    ColumnaTabla(
                      titulo: 'Días desc.',
                      numerica: true,
                      texto: (f) => f.textoDescuento,
                      valor: (f) => f.diasDescuento,
                      celda: (ctx, f) => Text(
                        f.textoDescuento,
                        style: TextStyle(
                          color: ctx.estados.alerta,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                )
              : null,
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Faltas del período')),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          children: [
            ...controles,
            if (listo)
              Padding(
                padding: const EdgeInsets.all(4),
                child: Text(
                  _lista.isEmpty
                      ? 'Ningún guardia tiene días de descuento en este período.'
                      : '${_lista.length} guardia(s) con descuento · de mayor '
                            'a menor',
                  style: tema.textTheme.titleSmall,
                ),
              ),
            for (final f in _lista) _FilaFalta(falta: f),
          ],
        ),
      ),
    );
  }
}

class _FilaFalta extends StatelessWidget {
  final FaltaPeriodo falta;

  const _FilaFalta({required this.falta});

  @override
  Widget build(BuildContext context) {
    final f = falta;
    final tema = Theme.of(context);
    final est = context.estados;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(f.nombre, style: tema.textTheme.titleMedium),
                  Text(
                    '${f.codigoCarnet.isEmpty ? 'Sin carnet' : f.codigoCarnet}'
                    ' · ${f.puestoNombre}',
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Días programados ${f.diasProgramados} · Ausencias '
                    '${f.ausencias} · Salidas anticipadas '
                    '${f.salidasAnticipadas} · Tardanzas no compensadas '
                    '${f.tardanzasNoCompensadas}',
                    style: tema.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              children: [
                Text(
                  f.textoDescuento,
                  style: tema.textTheme.headlineSmall?.copyWith(
                    color: est.alerta,
                  ),
                ),
                Text('día(s) desc.', style: tema.textTheme.bodySmall),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
