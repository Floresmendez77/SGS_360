// lib/features/rondas/puntos_control_page.dart
// "Puntos de control" (monitoreo y jefe_operaciones): elegir un puesto, ver
// sus puntos activos con su QR grande, crear y quitar puntos, y cambiar los
// minutos de ronda del puesto. Cada QR se comparte o imprime como PNG.
// El QR lleva el texto TAL CUAL de codigo_qr.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/errores.dart';
import '../guardias/guardias_service.dart' show GuardiasService, Puesto;
import '../monitoreo/comunes.dart';
import '../supervisores/supervisores_service.dart' show validarOrden;
import 'rondas_service.dart';
import 'rondas_widgets.dart';

class PuntosControlPage extends StatefulWidget {
  /// Puesto ya elegido (desde Administración).
  final Puesto? puestoInicial;

  const PuntosControlPage({super.key, this.puestoInicial});

  @override
  State<PuntosControlPage> createState() => _PuntosControlPageState();
}

class _PuntosControlPageState extends State<PuntosControlPage> {
  final _servicio = const RondasService();

  List<Puesto> _puestos = [];
  String? _errorPuestos;
  bool _cargandoPuestos = true;

  Puesto? _puesto;
  List<PuntoControl> _puntos = [];
  int? _rondaMinutos;
  bool _cargando = false;
  String? _error;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    final inicial = widget.puestoInicial;
    if (inicial != null) {
      _puesto = inicial;
      _puestos = [inicial];
      _cargar();
    }
    _cargarPuestos();
  }

  Future<void> _cargarPuestos() async {
    setState(() {
      _cargandoPuestos = true;
      _errorPuestos = null;
    });
    try {
      final p = await const GuardiasService().puestosActivos();
      final elegido = _puesto;
      if (mounted) {
        setState(() {
          // El puesto elegido se mantiene aunque esté inactivo.
          _puestos = elegido == null || p.any((x) => x.id == elegido.id)
              ? p
              : [elegido, ...p];
          if (elegido != null) {
            _puesto = _puestos.firstWhere((x) => x.id == elegido.id);
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => _errorPuestos = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargandoPuestos = false);
    }
  }

  Future<void> _cargar() async {
    final puesto = _puesto;
    if (puesto == null) return;
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final r = await Future.wait([
        _servicio.puntosDePuesto(puesto.id),
        _servicio.rondaMinutos(puesto.id),
      ]);
      if (!mounted || _puesto?.id != puesto.id) return;
      setState(() {
        _puntos = r[0] as List<PuntoControl>;
        _rondaMinutos = r[1] as int?;
      });
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _elegirPuesto(String? id) {
    if (id == null) return;
    setState(() {
      _puesto = _puestos.firstWhere((p) => p.id == id);
      _puntos = [];
      _rondaMinutos = null;
    });
    _cargar();
  }

  void _avisar(String texto) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  // ---------- Acciones ----------

  Future<void> _nuevoPunto() async {
    final puesto = _puesto;
    if (puesto == null) return;
    final siguiente = _puntos.isEmpty
        ? 1
        : _puntos.map((p) => p.orden).reduce((a, b) => a > b ? a : b) + 1;
    final datos = await showDialog<({String nombre, int orden})>(
      context: context,
      builder: (_) =>
          _DialogoNuevoPunto(puesto: puesto.nombre, ordenInicial: siguiente),
    );
    if (datos == null || !mounted) return;
    setState(() => _ocupado = true);
    try {
      await _servicio.crearPunto(
        puestoId: puesto.id,
        nombre: datos.nombre,
        orden: datos.orden,
      );
      if (mounted) _avisar('Punto "${datos.nombre}" creado.');
    } catch (e) {
      if (mounted) _avisar(mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
    await _cargar();
  }

  Future<void> _quitar(PuntoControl p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quitar punto'),
        content: Text(
          '¿Quitar "${p.nombre}" de ${_puesto?.nombre ?? 'este puesto'}?\n\n'
          'Su QR impreso dejará de servir en las rondas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Quitar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _ocupado = true);
    try {
      await _servicio.desactivarPunto(p.id);
      if (mounted) _avisar('Punto "${p.nombre}" quitado.');
    } catch (e) {
      if (mounted) _avisar(mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
    await _cargar();
  }

  Future<void> _cambiarMinutos() async {
    final puesto = _puesto;
    if (puesto == null) return;
    final minutos = await showDialog<int>(
      context: context,
      builder: (_) => _DialogoMinutos(inicial: _rondaMinutos ?? 30),
    );
    if (minutos == null || !mounted) return;
    setState(() => _ocupado = true);
    try {
      await _servicio.fijarRondaMinutos(puesto.id, minutos);
      if (mounted) _avisar('Minutos de ronda: $minutos.');
    } catch (e) {
      if (mounted) _avisar(mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
    await _cargar();
  }

  // ---------- Interfaz ----------

  @override
  Widget build(BuildContext context) {
    final puesto = _puesto;
    return Scaffold(
      appBar: AppBar(title: const Text('Puntos de control')),
      floatingActionButton: puesto == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _ocupado || _cargando ? null : _nuevoPunto,
              icon: const Icon(Icons.add),
              label: const Text('Nuevo punto'),
            ),
      body: RefreshIndicator(
        onRefresh: puesto == null ? _cargarPuestos : _cargar,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
          children: [
            if (_cargandoPuestos) const LinearProgressIndicator(),
            if (_errorPuestos != null)
              CajaError(_errorPuestos!, alReintentar: _cargarPuestos),
            DropdownButtonFormField<String>(
              initialValue: puesto?.id,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Puesto',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final p in _puestos)
                  DropdownMenuItem(value: p.id, child: Text(p.nombre)),
              ],
              onChanged: _ocupado ? null : _elegirPuesto,
            ),
            if (puesto != null) ...[
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.timer_outlined),
                  title: const Text('Minutos de ronda'),
                  subtitle: Text(
                    _rondaMinutos == null
                        ? 'Sin dato'
                        : '$_rondaMinutos min como mínimo',
                  ),
                  trailing: TextButton(
                    onPressed: _ocupado || _cargando ? null : _cambiarMinutos,
                    child: const Text('Cambiar'),
                  ),
                ),
              ),
              if (_cargando || _ocupado) const LinearProgressIndicator(),
              if (_error != null) CajaError(_error!, alReintentar: _cargar),
              if (!_cargando && _error == null && _puntos.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Este puesto todavía no tiene puntos de control. '
                    'Crea el primero con "Nuevo punto".',
                    textAlign: TextAlign.center,
                  ),
                ),
              if (_puntos.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                  child: Text(
                    '${_puntos.length} punto(s) activo(s)',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              for (final p in _puntos)
                _TarjetaPunto(
                  key: ValueKey(p.id),
                  punto: p,
                  puestoNombre: puesto.nombre,
                  ocupado: _ocupado,
                  alQuitar: () => _quitar(p),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Tarjeta de un punto con su QR grande, "Compartir / Imprimir" y "Quitar".
class _TarjetaPunto extends StatefulWidget {
  final PuntoControl punto;
  final String puestoNombre;
  final bool ocupado;
  final VoidCallback alQuitar;

  const _TarjetaPunto({
    super.key,
    required this.punto,
    required this.puestoNombre,
    required this.ocupado,
    required this.alQuitar,
  });

  @override
  State<_TarjetaPunto> createState() => _TarjetaPuntoState();
}

class _TarjetaPuntoState extends State<_TarjetaPunto> {
  final _clave = GlobalKey();
  bool _compartiendo = false;

  Future<void> _compartir() async {
    setState(() => _compartiendo = true);
    try {
      final p = widget.punto;
      await compartirComoPng(
        clave: _clave,
        nombreArchivo:
            'punto_${nombreArchivoSeguro(widget.puestoNombre)}_'
            '${p.orden}_${nombreArchivoSeguro(p.nombre)}.png',
        asunto: 'Punto de control ${p.nombre} · ${widget.puestoNombre}',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo compartir: ${mensajeDeError(e)}')),
        );
      }
    } finally {
      if (mounted) setState(() => _compartiendo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.punto;
    final tieneQr = p.contenidoQr != null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Center(
              child: RepaintBoundary(
                key: _clave,
                child: TarjetaQrPunto(
                  punto: p,
                  puestoNombre: widget.puestoNombre,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: !tieneQr || _compartiendo || widget.ocupado
                        ? null
                        : _compartir,
                    icon: _compartiendo
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.share),
                    label: const Text('Compartir / Imprimir'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: 'Quitar punto',
                  onPressed: widget.ocupado ? null : widget.alQuitar,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Lo que se ve y se exporta a PNG. Fondo blanco para imprimir.
class TarjetaQrPunto extends StatelessWidget {
  final PuntoControl punto;
  final String puestoNombre;

  const TarjetaQrPunto({
    super.key,
    required this.punto,
    required this.puestoNombre,
  });

  @override
  Widget build(BuildContext context) {
    const azul = Color(0xFF0B3D91);
    const negro = Color(0xFF1B1B1F);
    final qr = punto.contenidoQr;
    return Container(
      width: 300,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: azul, width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            color: azul,
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: const Text(
              'PUNTO DE CONTROL',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.5,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(
                  punto.nombre,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: negro,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  puestoNombre,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: azul,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Punto #${punto.orden}',
                  style: const TextStyle(color: negro, fontSize: 13),
                ),
                const SizedBox(height: 12),
                if (qr == null)
                  const SizedBox(
                    height: 220,
                    child: Center(
                      child: Text(
                        'Este punto no tiene código.',
                        style: TextStyle(color: negro),
                      ),
                    ),
                  )
                else
                  QrImageView(
                    data: qr,
                    size: 220,
                    backgroundColor: Colors.white,
                    errorStateBuilder: (_, _) => const Text(
                      'No se pudo dibujar el QR.',
                      style: TextStyle(color: negro),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DialogoNuevoPunto extends StatefulWidget {
  final String puesto;
  final int ordenInicial;

  const _DialogoNuevoPunto({required this.puesto, required this.ordenInicial});

  @override
  State<_DialogoNuevoPunto> createState() => _DialogoNuevoPuntoState();
}

class _DialogoNuevoPuntoState extends State<_DialogoNuevoPunto> {
  final _nombre = TextEditingController();
  late final _orden = TextEditingController(text: '${widget.ordenInicial}');
  String? _errorNombre;
  String? _errorOrden;

  @override
  void dispose() {
    _nombre.dispose();
    _orden.dispose();
    super.dispose();
  }

  void _aceptar() {
    final nombre = _nombre.text.trim();
    setState(() {
      _errorNombre = nombre.length < 2 ? 'Escribe el nombre del punto.' : null;
      _errorOrden = validarOrden(_orden.text);
    });
    if (_errorNombre != null || _errorOrden != null) return;
    Navigator.pop(context, (
      nombre: nombre,
      orden: int.parse(_orden.text.trim()),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nuevo punto de control'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.puesto),
            const SizedBox(height: 12),
            TextField(
              controller: _nombre,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 80,
              decoration: InputDecoration(
                labelText: 'Nombre (ej.: Portón norte)',
                errorText: _errorNombre,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _orden,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(3),
              ],
              decoration: InputDecoration(
                labelText: 'Orden',
                errorText: _errorOrden,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _aceptar, child: const Text('Crear')),
      ],
    );
  }
}

class _DialogoMinutos extends StatefulWidget {
  final int inicial;

  const _DialogoMinutos({required this.inicial});

  @override
  State<_DialogoMinutos> createState() => _DialogoMinutosState();
}

class _DialogoMinutosState extends State<_DialogoMinutos> {
  late final _minutos = TextEditingController(text: '${widget.inicial}');
  String? _error;

  @override
  void dispose() {
    _minutos.dispose();
    super.dispose();
  }

  void _aceptar() {
    final e = validarRondaMinutos(_minutos.text);
    setState(() => _error = e);
    if (e == null) Navigator.pop(context, int.parse(_minutos.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Minutos de ronda'),
      content: TextField(
        controller: _minutos,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(3),
        ],
        decoration: InputDecoration(
          labelText: 'Mínimo de minutos ($minRondaMinutos a $maxRondaMinutos)',
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _aceptar, child: const Text('Guardar')),
      ],
    );
  }
}
