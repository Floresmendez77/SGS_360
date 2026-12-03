// lib/features/expedientes/documentos_alertas_page.dart
// Documentos pendientes en solo lectura (documentos_alertas):
// - Jefe regional: pestaña "Documentos de mi región" (el servidor limita a
//   su región; sin expedientes ni cuentas).
// - Monitoreo, jefe de operaciones y gerencia: pantalla "Documentos" con
//   totales por región, filtro por región y botones para avisar al jefe
//   regional por WhatsApp o correo.
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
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
