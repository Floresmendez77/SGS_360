// lib/features/expedientes/documentos_alertas_page.dart
// Documentos pendientes en solo lectura (documentos_alertas):
// - Jefe regional: pestaña "Documentos de mi región" (el servidor limita a
//   su región; sin expedientes ni cuentas).
// - Monitoreo, jefe de operaciones y gerencia: pantalla "Documentos" con
//   totales por región, filtro por región y botones para avisar al jefe
//   regional por WhatsApp o correo.
// - En pantalla grande: tarjetas por región en cuadrícula y tabla con
//   orden, búsqueda, filtros y "Exportar Excel" (Paso 17).
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/responsivo.dart';
import '../../core/tabla.dart';
import '../monitoreo/comunes.dart';
import 'expedientes_modelos.dart';
import 'expedientes_service.dart';
import 'expedientes_widgets.dart';

/// Pantalla completa (monitoreo, jefe de operaciones, gerencia).
class DocumentosAlertasPage extends StatelessWidget {
  const DocumentosAlertasPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Documentos')),
    body: const DocumentosAlertasVista(),
  );
}

class DocumentosAlertasVista extends StatefulWidget {
  /// Jefe regional: sin filtro de región ni botones de aviso.
  final bool miRegion;

  const DocumentosAlertasVista({super.key, this.miRegion = false});

  @override
  State<DocumentosAlertasVista> createState() => _DocumentosAlertasVistaState();
}

class _DocumentosAlertasVistaState extends State<DocumentosAlertasVista>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const ExpedientesService();
  List<AlertaDocumento> _alertas = [];
  String? _region; // nombre de la región elegida (null = todas)
  String? _problema;
  bool _cargando = true;
  String? _error;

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
    });
    try {
      final l = await _servicio.alertas();
      if (!mounted) return;
      setState(() {
        _alertas = l;
        if (_region != null && !l.any((a) => a.regionNombre == _region)) {
          _region = null;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Widget _vistaTabla(
    BuildContext context,
    List<RegionPendientes> todas,
    List<AlertaDocumento> enRegion,
  ) {
    final tema = Theme.of(context);
    final filas = filtrarAlertas(enRegion, problema: _problema);
    return VistaTabla(
      arriba: [
        if (widget.miRegion)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Guardias de tu región con documentos vencidos, faltantes o '
              'por vencer. Pídeles que los entreguen a RRHH.',
              style: tema.textTheme.bodyMedium,
            ),
          ),
        FilaTotales(
          totales: totalesDe(enRegion),
          seleccion: _problema,
          alElegir: (p) => setState(() => _problema = p),
        ),
        if (!widget.miRegion && todas.length > 1) ...[
          const SizedBox(height: 8),
          CuadriculaTarjetas(
            espacio: 8,
            children: [
              for (final r in todas)
                _TarjetaRegion(
                  region: r,
                  seleccionada: _region == r.regionNombre,
                  alTocar: () => setState(
                    () => _region = _region == r.regionNombre
                        ? null
                        : r.regionNombre,
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        if (_cargando) const LinearProgressIndicator(),
        if (_error != null) CajaError(_error!, alReintentar: _cargar),
      ],
      tabla: TablaDatos<AlertaDocumento>(
        filas: filas,
        textoBuscar: 'Buscar guardia, carnet o puesto',
        ordenInicial: 5,
        vacio: 'No hay documentos pendientes.',
        acciones: [
          if (_region != null)
            InputChip(
              label: Text(_region!),
              onDeleted: () => setState(() => _region = null),
            ),
          if (!widget.miRegion) ...[
            MenuAvisarRegion(regiones: agruparPorRegion(filas)),
            BotonExportarAlertas(alertas: filas),
          ],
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
            texto: (a) => a.guardiaNombre,
          ),
          ColumnaTabla(titulo: 'Carnet', texto: (a) => a.codigoCarnet),
          ColumnaTabla(
            titulo: 'Región',
            ancho: 130,
            filtrable: !widget.miRegion,
            texto: (a) => a.regionNombre,
          ),
          ColumnaTabla(
            titulo: 'Puesto',
            ancho: 150,
            flex: 3,
            filtrable: true,
            texto: (a) => a.puestoNombre,
          ),
          ColumnaTabla(
            titulo: 'Documento',
            ancho: 140,
            filtrable: true,
            texto: (a) => a.tipoNombre,
          ),
          ColumnaTabla(
            titulo: 'Problema',
            ancho: 220,
            flex: 4,
            texto: (a) => textoAlerta(a),
            valor: (a) =>
                {'vencido': 0, 'faltante': 1, 'por_vencer': 2}[a.problema] ?? 9,
            celda: (_, a) => ChipEstado(a.problema, texto: textoAlerta(a)),
          ),
          ColumnaTabla(
            titulo: 'Vence',
            texto: (a) => a.fechaVencimiento == null
                ? '—'
                : fechaCorta(a.fechaVencimiento!),
            valor: (a) => a.fechaVencimiento ?? '9999',
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final tema = Theme.of(context);
    final todas = agruparPorRegion(_alertas);
    final enRegion = filtrarAlertas(_alertas, regionNombre: _region);
    final regiones = agruparPorRegion(
      filtrarAlertas(enRegion, problema: _problema),
    );
    final avisar = !widget.miRegion;
    if (context.usaTablas) return _vistaTabla(context, todas, enRegion);
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
        children: [
          if (widget.miRegion)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Text(
                'Guardias de tu región con documentos vencidos, faltantes o '
                'por vencer. Pídeles que los entreguen a RRHH.',
                style: tema.textTheme.bodyMedium,
              ),
            ),
          FilaTotales(
            totales: totalesDe(enRegion),
            seleccion: _problema,
            alElegir: (p) => setState(() => _problema = p),
          ),
          if (!widget.miRegion && todas.length > 1) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  ChoiceChip(
                    label: Text('Todas (${totalesDe(_alertas).guardias})'),
                    selected: _region == null,
                    onSelected: (_) => setState(() => _region = null),
                  ),
                  for (final r in todas)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: ChoiceChip(
                        label: Text('${r.regionNombre} (${r.guardias.length})'),
                        selected: _region == r.regionNombre,
                        onSelected: (_) =>
                            setState(() => _region = r.regionNombre),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (!widget.miRegion && _region == null && todas.length > 1) ...[
            const SizedBox(height: 12),
            _TablaRegiones(regiones: todas),
          ],
          if (avisar && regiones.isNotEmpty) ...[
            const SizedBox(height: 12),
            BotonesAviso(regiones: regiones),
          ],
          if (_cargando) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
          ],
          if (_error != null) CajaError(_error!, alReintentar: _cargar),
          if (!_cargando && _error == null && regiones.isEmpty)
            const MensajeVacio(
              icono: Icons.verified_outlined,
              texto: 'No hay documentos pendientes.',
            ),
          for (final r in regiones) ...[
            if (!widget.miRegion)
              EncabezadoRegion(region: r)
            else
              const SizedBox(height: 8),
            for (final g in r.guardias) TarjetaGuardiaPendiente(guardia: g),
          ],
        ],
      ),
    );
  }
}

class _TarjetaRegion extends StatelessWidget {
  final RegionPendientes region;
  final bool seleccionada;
  final VoidCallback alTocar;

  const _TarjetaRegion({
    required this.region,
    required this.seleccionada,
    required this.alTocar,
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final t = region.totales;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: seleccionada
              ? tema.colorScheme.primary
              : tema.colorScheme.outlineVariant,
          width: seleccionada ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: alTocar,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(region.regionNombre, style: tema.textTheme.titleMedium),
              Text(
                contar(t.guardias, 'guardia', 'guardias'),
                style: tema.textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChipEstado('vencido', texto: '${t.vencidos} vencidos'),
                  ChipEstado('faltante', texto: '${t.faltantes} faltantes'),
                  ChipEstado('por_vencer', texto: '${t.porVencer} por vencer'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Totales por región, en tarjeta compacta (no una tabla gigante).
class _TablaRegiones extends StatelessWidget {
  final List<RegionPendientes> regiones;

  const _TablaRegiones({required this.regiones});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    Widget n(String estado, int v) => SizedBox(
      width: 64,
      child: Align(
        alignment: Alignment.centerRight,
        child: ChipEstado(estado, texto: '$v'),
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          children: [
            for (final r in regiones)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        r.regionNombre,
                        style: tema.textTheme.titleSmall,
                      ),
                    ),
                    n('vencido', r.totales.vencidos),
                    n('faltante', r.totales.faltantes),
                    n('por_vencer', r.totales.porVencer),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
