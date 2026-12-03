// lib/features/rrhh/planilla_tab.dart
// Pestaña "Planilla": quincena (1–15 / 16–fin de mes), cálculo del servidor
// (calcular_planilla) por guardia con totales y avisos, cierre IRREVERSIBLE
// con doble confirmación (solo rrhh) y planillas cerradas en solo lectura.
// `soloLectura` (gerencia): sin botón de cerrar.
// En pantalla grande: controles y totales a la izquierda y la tabla de
// guardias a la derecha (Paso 17).
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/responsivo.dart';
import '../../core/tabla.dart';
import '../monitoreo/comunes.dart';
import 'planilla_cerrada_page.dart';
import 'planilla_service.dart';
import 'planilla_widgets.dart';

class PlanillaTab extends StatefulWidget {
  final bool soloLectura;

  const PlanillaTab({super.key, this.soloLectura = false});

  @override
  State<PlanillaTab> createState() => _PlanillaTabState();
}

class _PlanillaTabState extends State<PlanillaTab>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const PlanillaService();

  Quincena _q = Quincena.deFecha(hoyHonduras());
  List<LineaPlanilla> _lineas = [];
  bool _cargando = true;
  String? _error;

  List<PlanillaCerrada>? _cerradas;
  String? _errorCerradas;

  bool _cerrando = false;
  String? _errorCierre;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
      _errorCerradas = null;
      _errorCierre = null;
    });
    final q = _q;
    await Future.wait([_cargarCalculo(q), _cargarCerradas()]);
    if (mounted) setState(() => _cargando = false);
  }

  Future<void> _cargarCalculo(Quincena q) async {
    try {
      final l = await _servicio.calcularPlanilla(q);
      if (mounted && q == _q) setState(() => _lineas = l);
    } catch (e) {
      if (mounted && q == _q) {
        setState(() {
          _lineas = [];
          _error = mensajeDeError(e);
        });
      }
    }
  }

  Future<void> _cargarCerradas() async {
    try {
      final c = await _servicio.planillasCerradas();
      if (mounted) setState(() => _cerradas = c);
    } catch (e) {
      if (mounted) setState(() => _errorCerradas = mensajeDeError(e));
    }
  }

  void _cambiar(Quincena q) {
    setState(() {
      _q = q;
      _lineas = [];
    });
    _cargar();
  }

  bool get _yaCerrada =>
      _cerradas?.any((p) => p.desde == _q.desde && p.hasta == _q.hasta) ??
      false;

  Future<void> _cerrar() async {
    final q = _q;
    final paso1 = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final esquema = Theme.of(ctx).colorScheme;
        return AlertDialog(
          icon: Icon(Icons.warning_amber, color: esquema.error, size: 40),
          title: const Text('Cerrar planilla'),
          content: Text(
            'Vas a cerrar la planilla del ${q.texto} '
            '(${fechaCorta(q.desde)} al ${fechaCorta(q.hasta)}).\n\n'
            '• Es IRREVERSIBLE: no existe forma de reabrirla.\n'
            '• CONGELA las asistencias del período: ya no se podrán corregir '
            'tardanzas, ausencias ni salidas de esas fechas.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: esquema.error,
                foregroundColor: esquema.onError,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Entiendo, continuar'),
            ),
          ],
        );
      },
    );
    if (paso1 != true || !mounted) return;
    final paso2 = await showDialog<bool>(
      context: context,
      builder: (_) => _ConfirmarPalabra(quincena: q),
    );
    if (paso2 != true || !mounted) return;

    setState(() {
      _cerrando = true;
      _errorCierre = null;
    });
    try {
      await _servicio.cerrarPlanilla(q);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.lock),
          title: const Text('Planilla cerrada'),
          content: Text(
            'La planilla del ${q.texto} quedó cerrada y sus asistencias '
            'congeladas.',
          ),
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
      if (mounted) setState(() => _errorCierre = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cerrando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final esquema = Theme.of(context).colorScheme;
    final t = totalesPlanilla(_lineas);
    final sinSalario = _lineas.where((l) => l.sinSalario).toList();
    final hayCalculo = !_cargando && _error == null;
    final tablas = context.usaTablas;
    final contenido = ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        if (widget.soloLectura)
          const Card(
            child: ListTile(
              leading: Icon(Icons.visibility),
              title: Text('Solo lectura'),
              subtitle: Text('El cierre de la planilla lo hace RRHH.'),
            ),
          ),
        _selector(context),
        const SizedBox(height: 4),
        if (_cargando) const LinearProgressIndicator(),
        if (_error != null) CajaError(_error!, alReintentar: _cargar),
        if (hayCalculo) ...[
          if (_yaCerrada)
            Card(
              child: ListTile(
                leading: const Icon(Icons.lock),
                title: const Text('Esta quincena ya está cerrada'),
                subtitle: const Text(
                  'Abajo, en "Planillas cerradas", está lo que quedó '
                  'congelado.',
                ),
              ),
            ),
          TotalesPlanillaCard(t),
          if (t.tardanzasPendientes > 0)
            _aviso(
              context,
              'Faltan ${t.tardanzasPendientes} tardanza(s) por resolver '
              '${widget.soloLectura ? '(las resuelve RRHH).' : '(pestaña Tardanzas).'}',
            ),
          if (sinSalario.isNotEmpty)
            _aviso(
              context,
              '${sinSalario.length} guardia(s) sin salario: '
              '${sinSalario.map((l) => l.nombre).join(', ')}.',
            ),
          if (!widget.soloLectura) ...[
            if (_errorCierre != null) CajaError(_errorCierre!),
            if (_cerrando) const LinearProgressIndicator(),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: esquema.error,
                  foregroundColor: esquema.onError,
                ),
                onPressed: t.sePuedeCerrar && !_yaCerrada && !_cerrando
                    ? _cerrar
                    : null,
                icon: const Icon(Icons.lock_outline),
                label: const Text('Cerrar planilla'),
              ),
            ),
            if (!t.sePuedeCerrar && !_yaCerrada)
              Text(
                t.guardias == 0
                    ? 'No hay guardias en el cálculo de esta quincena.'
                    : 'Para cerrar: resuelve todas las tardanzas y fija el '
                          'salario de todos los guardias.',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
          ],
          const AyudaPlanilla(),
          if (!tablas) ...[
            if (_lineas.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'El servidor no devolvió guardias para esta quincena.',
                  textAlign: TextAlign.center,
                ),
              ),
            for (final l in _lineas) LineaPlanillaCard(l),
          ],
        ],
        const SizedBox(height: 16),
        _cerradasSeccion(context),
      ],
    );
    if (!tablas) return RefreshIndicator(onRefresh: _cargar, child: contenido);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: 380, child: contenido),
        Expanded(child: VistaTabla(tabla: hayCalculo ? _tabla(context) : null)),
      ],
    );
  }

  Widget _tabla(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    ColumnaTabla<LineaPlanilla> n(
      String titulo,
      int Function(LineaPlanilla) v,
    ) => ColumnaTabla(
      titulo: titulo,
      numerica: true,
      ancho: 96,
      flex: 2,
      texto: (l) => '${v(l)}',
      valor: (l) => v(l),
    );
    ColumnaTabla<LineaPlanilla> l(
      String titulo,
      double Function(LineaPlanilla) v,
    ) => ColumnaTabla(
      titulo: titulo,
      numerica: true,
      ancho: 110,
      flex: 2,
      texto: (x) => formatoLempiras(v(x)),
      valor: (x) => v(x),
    );
    return TablaDatos<LineaPlanilla>(
      filas: _lineas,
      textoBuscar: 'Buscar guardia',
      ordenInicial: 0,
      vacio: 'El servidor no devolvió guardias para esta quincena.',
      acciones: [
        IconButton(
          tooltip: 'Actualizar',
          onPressed: _cargar,
          icon: const Icon(Icons.refresh),
        ),
      ],
      columnas: [
        ColumnaTabla(
          titulo: 'Guardia',
          ancho: 200,
          flex: 5,
          texto: (x) => x.nombre,
          celda: (_, x) => Text(
            x.nombre,
            style: x.sinSalario ? TextStyle(color: esquema.error) : null,
          ),
        ),
        n('Programados', (x) => x.diasProgramados),
        n('Ausencias', (x) => x.ausencias),
        n('Salidas', (x) => x.salidasAnticipadas),
        n('Tardanzas', (x) => x.tardanzasNoCompensadas),
        n('Días desc.', (x) => x.diasDescuento),
        n('A pagar', (x) => x.diasAPagar),
        ColumnaTabla(
          titulo: 'Salario diario',
          numerica: true,
          ancho: 110,
          texto: (x) =>
              x.sinSalario ? 'Sin salario' : formatoLempiras(x.salarioDiario!),
          valor: (x) => x.salarioDiario ?? -1,
        ),
        l('Bruto', (x) => x.bruto),
        l('Descuento', (x) => x.descuento),
        l('Neto', (x) => x.neto),
      ],
    );
  }

  Widget _selector(BuildContext context) {
    final tema = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Mes anterior',
                  onPressed: () => _cambiar(_q.mesAnterior()),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    _q.mesTexto,
                    textAlign: TextAlign.center,
                    style: tema.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Mes siguiente',
                  onPressed: () => _cambiar(_q.mesSiguiente()),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            SegmentedButton<bool>(
              segments: [
                const ButtonSegment(value: true, label: Text('1–15')),
                ButtonSegment(
                  value: false,
                  label: Text('16–${finDeMes(_q.anio, _q.mes)}'),
                ),
              ],
              selected: {_q.primera},
              showSelectedIcon: false,
              onSelectionChanged: (s) => _cambiar(_q.conPrimera(s.first)),
            ),
            const SizedBox(height: 4),
            Text('${fechaCorta(_q.desde)} al ${fechaCorta(_q.hasta)}'),
          ],
        ),
      ),
    );
  }

  Widget _aviso(BuildContext context, String texto) {
    final esquema = Theme.of(context).colorScheme;
    return Card(
      color: esquema.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(Icons.error_outline, color: esquema.onErrorContainer),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                texto,
                style: TextStyle(
                  color: esquema.onErrorContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cerradasSeccion(BuildContext context) {
    final tema = Theme.of(context);
    final cerradas = _cerradas;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Planillas cerradas', style: tema.textTheme.titleLarge),
        const SizedBox(height: 4),
        if (_errorCerradas != null)
          CajaError(_errorCerradas!, alReintentar: _cargar)
        else if (cerradas == null)
          const LinearProgressIndicator()
        else if (cerradas.isEmpty)
          const Text('Todavía no hay planillas cerradas.')
        else
          for (final p in cerradas)
            Card(
              child: ListTile(
                leading: const Icon(Icons.lock),
                title: Text('${fechaCorta(p.desde)} – ${fechaCorta(p.hasta)}'),
                subtitle: Text(
                  p.cerradaEn == null
                      ? 'Cerrada'
                      : 'Cerrada el ${momentoHonduras(p.cerradaEn!)}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PlanillaCerradaPage(planilla: p),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

/// Segunda confirmación: hay que escribir la palabra CERRAR.
class _ConfirmarPalabra extends StatefulWidget {
  final Quincena quincena;

  const _ConfirmarPalabra({required this.quincena});

  @override
  State<_ConfirmarPalabra> createState() => _ConfirmarPalabraState();
}

class _ConfirmarPalabraState extends State<_ConfirmarPalabra> {
  final _texto = TextEditingController();

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  bool get _ok => _texto.text.trim() == 'CERRAR';

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Confirmación final'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Escribe CERRAR (en mayúsculas) para cerrar la planilla del '
            '${widget.quincena.texto}. Esta acción no se puede deshacer.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _texto,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              hintText: 'CERRAR',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: esquema.error,
            foregroundColor: esquema.onError,
          ),
          onPressed: _ok ? () => Navigator.pop(context, true) : null,
          child: const Text('Cerrar planilla'),
        ),
      ],
    );
  }
}
