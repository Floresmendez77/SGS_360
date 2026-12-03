// lib/features/expedientes/expedientes_tab.dart
// Pestaña "Expedientes" (RRHH edita; Administración solo lee):
// - Arriba, totales de Vencidos, Faltantes y Por vencer (tocar filtra).
// - Guardias con pendientes agrupados por región (documentos_alertas), con
//   "Avisar" por región (WhatsApp o correo).
// - Buscador por nombre o carnet, "Solo con pendientes" y "Ver todos"
//   (expedientes_listar). Tocar un guardia abre su expediente.
// - En pantalla grande: totales y tabla de guardias (expedientes_listar)
//   con orden, búsqueda, filtros, "Avisar" y "Exportar Excel" (Paso 17).
// - RRHH: botón "+ Nuevo expediente" (elige el guardia y lo llena).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/responsivo.dart';
import '../../core/tabla.dart';
import '../../core/tema.dart';
import '../monitoreo/comunes.dart';
import 'expediente_page.dart';
import 'expedientes_modelos.dart';
import 'expedientes_service.dart';
import 'expedientes_widgets.dart';

class ExpedientesTab extends StatefulWidget {
  final bool soloLectura;

  const ExpedientesTab({super.key, this.soloLectura = false});

  @override
  State<ExpedientesTab> createState() => _ExpedientesTabState();
}

class _ExpedientesTabState extends State<ExpedientesTab>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const ExpedientesService();
  final _buscar = TextEditingController();
  Timer? _espera;

  List<AlertaDocumento> _alertas = [];
  List<ResumenExpediente> _resumenes = [];
  bool _soloPendientes = true;
  String? _problema;
  bool _cargando = true;
  bool _cargandoLista = false;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  /// Con búsqueda o "Ver todos" se usa expedientes_listar.
  bool get _modoLista =>
      _usaTablas || !_soloPendientes || _buscar.text.trim().isNotEmpty;
  bool _usaTablas = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final t = context.usaTablas;
    final cambio = t && !_usaTablas;
    _usaTablas = t;
    if (cambio && !_cargando) _cargarLista();
  }

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _espera?.cancel();
    _buscar.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final l = await _servicio.alertas();
      if (!mounted) return;
      setState(() => _alertas = l);
      if (_modoLista) await _cargarLista();
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _cargarLista() async {
    setState(() {
      _cargandoLista = true;
      _error = null;
    });
    try {
      final l = await _servicio.listar(
        buscar: _buscar.text,
        soloPendientes: _soloPendientes,
      );
      if (mounted) setState(() => _resumenes = l);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargandoLista = false);
    }
  }

  void _alEscribir(String _) {
    _espera?.cancel();
    setState(() {});
    if (_modoLista) {
      _espera = Timer(const Duration(milliseconds: 400), _cargarLista);
    }
  }

  void _cambiarPendientes(bool v) {
    setState(() => _soloPendientes = v);
    if (_modoLista) _cargarLista();
  }

  Future<void> _abrir(String guardiaId, String nombre) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ExpedientePage(
          guardiaId: guardiaId,
          nombre: nombre,
          soloLectura: widget.soloLectura,
        ),
      ),
    );
    if (mounted) await _cargar();
  }

  Future<void> _nuevo() async {
    await nuevoExpediente(context);
    if (mounted) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final cuerpo = _usaTablas ? _vistaTabla(context) : _vistaLista(context);
    if (widget.soloLectura) return cuerpo;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'nuevo_expediente',
        onPressed: _nuevo,
        icon: const Icon(Icons.add),
        label: const Text('Nuevo expediente'),
      ),
      body: cuerpo,
    );
  }

  Widget _vistaLista(BuildContext context) {
    final tema = Theme.of(context);
    final filtradas = filtrarAlertas(_alertas, problema: _problema);
    final regiones = agruparPorRegion(filtradas);
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
        children: [
          FilaTotales(
            totales: totalesDe(_alertas),
            seleccion: _problema,
            alElegir: (p) => setState(() {
              _problema = p;
              if (p != null && _modoLista) {
                _soloPendientes = true;
                _buscar.clear();
              }
            }),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _buscar,
            onChanged: _alEscribir,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Buscar por nombre o carnet',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _buscar.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Limpiar',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _buscar.clear();
                        _alEscribir('');
                      },
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              FilterChip(
                label: const Text('Solo con pendientes'),
                selected: _soloPendientes,
                onSelected: _cambiarPendientes,
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _soloPendientes
                    ? () {
                        setState(() => _problema = null);
                        _cambiarPendientes(false);
                      }
                    : null,
                icon: const Icon(Icons.people_outline),
                label: const Text('Ver todos'),
              ),
            ],
          ),
          if (_cargando || _cargandoLista) const LinearProgressIndicator(),
          if (_error != null) CajaError(_error!, alReintentar: _cargar),
          if (_modoLista)
            ..._lista(tema)
          else ...[
            if (!_cargando && _error == null && regiones.isEmpty)
              MensajeVacio(
                icono: Icons.verified_outlined,
                texto: _problema == null
                    ? 'Todos los expedientes están al día.'
                    : 'No hay documentos ${nombreEstado(_problema!).toLowerCase()}.',
              ),
            for (final r in regiones) ...[
              EncabezadoRegion(region: r, puedeAvisar: true),
              for (final g in r.guardias)
                TarjetaGuardiaPendiente(
                  guardia: g,
                  alTocar: () => _abrir(g.guardiaId, g.nombre),
                ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _vistaTabla(BuildContext context) {
    final est = context.estados;
    Widget contador(int n, String estado) =>
        n == 0 ? const Text('0') : ChipEstado(estado, texto: '$n');
    return VistaTabla(
      arriba: [
        FilaTotales(totales: totalesDe(_alertas)),
        const SizedBox(height: 8),
        if (_cargando || _cargandoLista) const LinearProgressIndicator(),
        if (_error != null) CajaError(_error!, alReintentar: _cargar),
      ],
      tabla: TablaDatos<ResumenExpediente>(
        filas: _resumenes,
        textoBuscar: 'Buscar por nombre o carnet',
        ordenInicial: 7,
        ascendenteInicial: false,
        vacio: 'No se encontraron guardias.',
        alTocar: (r) => _abrir(r.guardiaId, r.nombre),
        acciones: [
          FilterChip(
            label: const Text('Solo con pendientes'),
            selected: _soloPendientes,
            onSelected: (v) {
              setState(() => _soloPendientes = v);
              _cargarLista();
            },
          ),
          MenuAvisarRegion(regiones: agruparPorRegion(_alertas)),
          BotonExportarAlertas(alertas: _alertas),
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
            flex: 4,
            texto: (r) => r.nombre,
          ),
          ColumnaTabla(titulo: 'Carnet', texto: (r) => r.codigoCarnet),
          ColumnaTabla(
            titulo: 'Región',
            ancho: 130,
            filtrable: true,
            texto: (r) => r.regionNombre,
          ),
          ColumnaTabla(
            titulo: 'Puesto',
            ancho: 150,
            flex: 3,
            filtrable: true,
            texto: (r) => r.puestoNombre,
          ),
          ColumnaTabla(
            titulo: 'Proyecto',
            filtrable: true,
            texto: (r) => r.proyecto ?? '—',
          ),
          ColumnaTabla(
            titulo: 'Ingreso',
            texto: (r) =>
                r.fechaIngreso == null ? '—' : fechaCorta(r.fechaIngreso!),
            valor: (r) => r.fechaIngreso ?? '',
          ),
          ColumnaTabla(
            titulo: 'Al día',
            ancho: 130,
            texto: (r) => '${r.docsOk} de ${r.docsTotal}',
            valor: (r) => r.avance,
            celda: (_, r) => Row(
              children: [
                Expanded(
                  child: LinearProgressIndicator(
                    value: r.avance,
                    minHeight: 6,
                    color: r.tienePendientes ? est.tarde : est.ok,
                    backgroundColor: est.neutroFondo,
                  ),
                ),
                const SizedBox(width: 8),
                Text('${r.docsOk}/${r.docsTotal}'),
              ],
            ),
          ),
          ColumnaTabla(
            titulo: 'Vencidos',
            numerica: true,
            ancho: 96,
            texto: (r) => '${r.vencidos}',
            valor: (r) => r.vencidos,
            celda: (_, r) => contador(r.vencidos, 'vencido'),
          ),
          ColumnaTabla(
            titulo: 'Faltantes',
            numerica: true,
            ancho: 96,
            texto: (r) => '${r.faltantes}',
            valor: (r) => r.faltantes,
            celda: (_, r) => contador(r.faltantes, 'faltante'),
          ),
          ColumnaTabla(
            titulo: 'Por vencer',
            numerica: true,
            ancho: 96,
            texto: (r) => '${r.porVencer}',
            valor: (r) => r.porVencer,
            celda: (_, r) => contador(r.porVencer, 'por_vencer'),
          ),
        ],
      ),
    );
  }

  List<Widget> _lista(ThemeData tema) {
    if (!_cargandoLista && _error == null && _resumenes.isEmpty) {
      return const [
        MensajeVacio(
          icono: Icons.person_search,
          texto: 'No se encontraron guardias.',
        ),
      ];
    }
    final grupos = agruparResumenesPorRegion(_resumenes);
    return [
      for (final e in grupos.entries) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
          child: Row(
            children: [
              Icon(
                Icons.place_outlined,
                size: 20,
                color: tema.colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(child: Text(e.key, style: tema.textTheme.titleMedium)),
              Text('${e.value.length}', style: tema.textTheme.bodySmall),
            ],
          ),
        ),
        for (final r in e.value)
          _TarjetaResumen(
            resumen: r,
            alTocar: () => _abrir(r.guardiaId, r.nombre),
          ),
      ],
    ];
  }
}

class _TarjetaResumen extends StatelessWidget {
  final ResumenExpediente resumen;
  final VoidCallback alTocar;

  const _TarjetaResumen({required this.resumen, required this.alTocar});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final r = resumen;
    final est = context.estados;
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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.nombre, style: tema.textTheme.titleMedium),
                        Text(
                          [
                            r.puestoNombre,
                            if (r.codigoCarnet.isNotEmpty) r.codigoCarnet,
                            if (r.proyecto != null) r.proyecto!,
                            if (r.fechaIngreso != null)
                              'ingresó ${fechaCorta(r.fechaIngreso!)}',
                          ].join(' · '),
                          style: tema.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: r.avance,
                        minHeight: 6,
                        color: r.tienePendientes ? est.tarde : est.ok,
                        backgroundColor: est.neutroFondo,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${r.docsOk} de ${r.docsTotal} al día',
                    style: tema.textTheme.bodySmall,
                  ),
                ],
              ),
              if (r.tienePendientes) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (r.vencidos > 0)
                      ChipEstado(
                        'vencido',
                        texto: contar(r.vencidos, 'vencido', 'vencidos'),
                      ),
                    if (r.faltantes > 0)
                      ChipEstado(
                        'faltante',
                        texto: contar(r.faltantes, 'faltante', 'faltantes'),
                      ),
                    if (r.porVencer > 0)
                      ChipEstado(
                        'por_vencer',
                        texto: '${r.porVencer} por vencer',
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
