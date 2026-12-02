// lib/features/ausencias/ausencias_page.dart
// "Ausencias" (incapacidades, permisos y vacaciones). RRHH puede registrar
// y anular (puedeEditar); monitoreo, jefe_operaciones y gerencia la ven en
// solo lectura. Interruptor "Mostrar anuladas".
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/tema.dart';
import '../monitoreo/comunes.dart';
import '../rrhh/dialogo_motivo.dart';
import 'ausencias_service.dart';
import 'ausencias_widgets.dart';
import 'registrar_ausencia_page.dart';

class AusenciasPage extends StatefulWidget {
  final bool puedeEditar;

  /// Sin AppBar (para ponerla dentro de una pestaña).
  final bool embebida;

  const AusenciasPage({
    super.key,
    this.puedeEditar = false,
    this.embebida = false,
  });

  @override
  State<AusenciasPage> createState() => _AusenciasPageState();
}

class _AusenciasPageState extends State<AusenciasPage> {
  final _servicio = const AusenciasService();
  List<Ausencia> _lista = [];
  bool _anuladas = false;
  bool _cargando = true;
  String? _error;
  String? _anulando;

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
      final l = await _servicio.listar(incluirAnuladas: _anuladas);
      if (mounted) setState(() => _lista = l);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _registrar() async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const RegistrarAusenciaPage()),
    );
    if (ok != true || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Ausencia registrada.')));
    await _cargar();
  }

  Future<void> _anular(Ausencia a) async {
    final motivo = await pedirMotivoYConfirmar(
      context,
      titulo: 'Anular ausencia',
      resumen:
          '${nombreTipoAusencia(a.tipo)} de ${a.nombre}, ${a.rango} '
          '(${textoDias(a.dias)}).\n\nSi se anula, esos días vuelven a '
          'contar como asistencia normal.',
      ayuda: 'Ejemplo: "registrada por error".',
      textoBoton: 'Anular',
    );
    if (motivo == null || !mounted) return;
    setState(() => _anulando = a.id);
    try {
      await _servicio.anular(a.id, motivo);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Ausencia anulada.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(mensajeDeError(e))));
      }
    } finally {
      if (mounted) setState(() => _anulando = null);
    }
    if (mounted) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.embebida ? null : AppBar(title: const Text('Ausencias')),
      floatingActionButton: widget.puedeEditar
          ? FloatingActionButton.extended(
              onPressed: _registrar,
              icon: const Icon(Icons.add),
              label: const Text('Registrar ausencia'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Mostrar anuladas'),
              value: _anuladas,
              onChanged: _cargando
                  ? null
                  : (v) {
                      setState(() => _anuladas = v);
                      _cargar();
                    },
            ),
            Text(
              'Del último mes y los próximos dos meses.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            if (_cargando) const LinearProgressIndicator(),
            if (_error != null) CajaError(_error!, alReintentar: _cargar),
            if (!_cargando && _error == null && _lista.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'No hay ausencias registradas.',
                  textAlign: TextAlign.center,
                ),
              ),
            for (final a in _lista) _tarjeta(context, a),
          ],
        ),
      ),
    );
  }

  Widget _tarjeta(BuildContext context, Ausencia a) {
    final tema = Theme.of(context);
    final est = context.estados;
    final tachado = a.anulada
        ? TextStyle(decoration: TextDecoration.lineThrough, color: est.neutro)
        : null;
    return Opacity(
      opacity: a.anulada ? 0.7 : 1,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      a.codigoCarnet.isEmpty
                          ? a.nombre
                          : '${a.nombre} (${a.codigoCarnet})',
                      style: tema.textTheme.titleMedium?.merge(tachado),
                    ),
                  ),
                  ChipTipoAusencia(tipo: a.tipo),
                ],
              ),
              Text(
                '${a.rango} · ${textoDias(a.dias)}',
                style: tachado ?? tema.textTheme.bodyMedium,
              ),
              const SizedBox(height: 4),
              Text(a.motivo, style: tachado),
              if (a.anulada) ...[
                const SizedBox(height: 4),
                Text(
                  'Anulada',
                  style: TextStyle(
                    color: est.neutro,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
                if (a.motivoAnulacion != null)
                  Text(
                    'Motivo de anulación: ${a.motivoAnulacion}',
                    style: TextStyle(color: est.neutro),
                  ),
              ] else if (widget.puedeEditar)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _anulando != null ? null : () => _anular(a),
                    icon: _anulando == a.id
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.block),
                    label: const Text('Anular'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
