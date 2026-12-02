// lib/features/rondas/ronda_en_curso_page.dart
// Ronda en curso del jefe regional: progreso "3 de 8 puntos", lista de
// puntos (sin códigos), contador "18:20 de 30:00 mínimo", escanear el
// siguiente punto (QR + ubicación → escanear_punto) y terminar la ronda.
// El contador parte de los minutos que devuelve el servidor y solo avanza
// en pantalla; la app no decide si se cumplió el mínimo. Se refresca al
// volver a la pantalla y cada 30 s. Al terminar cierra devolviendo un
// ResultadoRonda.
import 'dart:async';

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/tema.dart';
import '../../core/ubicacion.dart';
import '../auth/boton_salir.dart';
import '../guardias/guardias_service.dart' show Puesto;
import '../monitoreo/comunes.dart';
import '../reportes/nuevo_reporte_page.dart';
import 'escaner_qr_page.dart';
import 'rondas_service.dart';
import 'rondas_widgets.dart';

class RondaEnCursoPage extends StatefulWidget {
  final String rondaId;
  final String puestoNombre;

  const RondaEnCursoPage({
    super.key,
    required this.rondaId,
    required this.puestoNombre,
  });

  @override
  State<RondaEnCursoPage> createState() => _RondaEnCursoPageState();
}

class _RondaEnCursoPageState extends State<RondaEnCursoPage>
    with WidgetsBindingObserver {
  final _servicio = const RondasService();

  ParadaRonda? _parada;
  List<PuntoProgreso> _puntos = [];
  String? _error;
  bool _cargando = false;

  // Contador: segundos base (del servidor) + lo transcurrido desde la
  // última lectura, medido con un cronómetro (no con la hora del teléfono).
  int _segundosBase = 0;
  final _cronometro = Stopwatch();
  Timer? _tic;
  Timer? _refresco;

  String? _progreso; // no nulo mientras se escanea o se termina
  bool _avisoMoverse = false;

  bool get _ocupado => _progreso != null;

  int get _segundos => _segundosBase + _cronometro.elapsed.inSeconds;
  int get _escaneados => _parada?.puntosEscaneados ?? 0;
  int get _total => _parada?.puntosTotal ?? _puntos.length;
  int get _minimo => _parada?.minutosRequeridos ?? 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cargar();
    _tic = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _refresco = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && !_ocupado && !_cargando) _cargar();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tic?.cancel();
    _refresco?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_ocupado) _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final r = await Future.wait([
        _servicio.paradaDeRonda(widget.rondaId),
        _servicio.progreso(widget.rondaId),
      ]);
      if (!mounted) return;
      final parada = r[0] as ParadaRonda?;
      final antes = _parada == null ? -1 : _segundos;
      setState(() {
        _parada = parada;
        _puntos = r[1] as List<PuntoProgreso>;
        if (parada == null) {
          _error = 'No se encontró esta ronda entre las rondas de hoy.';
        } else {
          _segundosBase = rebasarSegundos(antes, parada.segundosServidor);
          _cronometro
            ..reset()
            ..start();
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  // ---------- Escanear ----------

  Future<void> _escanear() async {
    final qr = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const EscanerQrPage(
          titulo: 'Punto de control',
          instruccion: 'Apunta la cámara al QR del punto de control.',
        ),
      ),
    );
    if (!mounted) return;
    if (qr == null) {
      await _cargar(); // al volver a la pantalla
      return;
    }
    setState(() => _progreso = 'Obteniendo ubicación…');
    try {
      final pos = await obtenerPosicion(para: 'escanear el punto');
      if (!mounted) return;
      setState(() => _progreso = 'Registrando punto…');
      final r = await _servicio.escanearPunto(
        rondaId: widget.rondaId,
        qr: qr,
        latitud: pos.latitude,
        longitud: pos.longitude,
      );
      if (!mounted) return;
      await HapticFeedback.mediumImpact();
      if (!mounted) return;
      setState(() => _avisoMoverse = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(r.mensaje),
          duration: const Duration(seconds: 3),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _progreso = null);
      await HapticFeedback.heavyImpact();
      if (!mounted) return;
      await mostrarAviso(
        context,
        titulo: 'No se registró el punto',
        mensaje: mensajeDeError(e),
        icono: Icons.warning_amber,
      );
    } finally {
      if (mounted) setState(() => _progreso = null);
    }
    if (mounted) await _cargar();
  }

  // ---------- Reportar ----------

  Future<void> _reportar() async {
    final parada = _parada;
    if (parada == null) return;
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => NuevoReportePage(
          regionId: parada.regionId,
          puestoFijo: Puesto(parada.puestoId, widget.puestoNombre),
          rondaId: widget.rondaId,
        ),
      ),
    );
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Reporte enviado.')));
    }
  }

  // ---------- Terminar ----------

  Future<void> _terminar() async {
    final segundos = _segundos;
    final advertir = advertirIncompleta(
      escaneados: _escaneados,
      total: _total,
      segundos: segundos,
      minutosMinimo: _minimo,
    );
    final motivos = motivosIncompleta(
      escaneados: _escaneados,
      total: _total,
      segundos: segundos,
      minutosMinimo: _minimo,
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(advertir ? Icons.warning_amber : Icons.flag_outlined),
        title: Text(
          advertir ? 'La ronda quedará incompleta' : 'Terminar ronda',
        ),
        content: Text(
          advertir
              ? '${motivos.join('\n')}\n\n¿Terminar la ronda de todos modos?'
              : 'Se tomará tu ubicación actual.\n\n¿Terminar la ronda?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Seguir en la ronda'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(advertir ? 'Terminar incompleta' : 'Terminar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _progreso = 'Obteniendo ubicación…');
    final String situacion;
    try {
      final pos = await obtenerPosicion(para: 'terminar la ronda');
      if (!mounted) return;
      setState(() => _progreso = 'Terminando ronda…');
      situacion = await _servicio.terminarRonda(
        rondaId: widget.rondaId,
        latitud: pos.latitude,
        longitud: pos.longitude,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _progreso = null);
      await mostrarAviso(
        context,
        titulo: 'No se pudo terminar',
        mensaje: mensajeDeError(e),
        icono: Icons.warning_amber,
      );
      if (mounted) await _cargar();
      return;
    }

    // La ronda ya terminó en el servidor: leer puntos y minutos finales.
    if (!mounted) return;
    setState(() => _progreso = 'Leyendo resultado…');
    ParadaRonda? fin;
    try {
      fin = await _servicio.paradaDeRonda(widget.rondaId);
    } catch (_) {
      fin = null; // se muestra igual el resultado del servidor
    }
    if (!mounted) return;
    Navigator.of(context).pop(
      ResultadoRonda(
        situacion: situacion,
        puestoNombre: widget.puestoNombre,
        escaneados: fin?.puntosEscaneados,
        total: fin?.puntosTotal,
        minutos: fin?.minutos,
        minutosRequeridos: fin?.minutosRequeridos,
      ),
    );
  }

  // ---------- Interfaz ----------

  @override
  Widget build(BuildContext context) {
    final terminada = _parada != null && !_parada!.enCurso;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ronda en curso'),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _cargando || _ocupado ? null : _cargar,
            icon: const Icon(Icons.refresh),
          ),
          const BotonSalir(),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Text(
              widget.puestoNombre,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            if (_cargando && _parada == null) const LinearProgressIndicator(),
            if (_error != null) CajaError(_error!, alReintentar: _cargar),
            if (terminada)
              CajaError(
                'Esta ronda ya no está en curso '
                '(${chipRonda(_parada!.situacion).texto}).',
              ),
            if (_parada != null) ...[
              _tarjetaProgreso(context),
              const SizedBox(height: 8),
              _tarjetaTiempo(context),
            ],
            if (_avisoMoverse) ...[
              const SizedBox(height: 8),
              _avisoMoverseCard(context),
            ],
            const SizedBox(height: 16),
            Text(
              'Puntos de control',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            if (_puntos.isEmpty && !_cargando && _error == null)
              const Text('El servidor no devolvió puntos para esta ronda.'),
            for (final p in _puntos) _filaPunto(context, p),
          ],
        ),
      ),
      bottomNavigationBar: terminada ? null : _barraAcciones(context),
    );
  }

  Widget _tarjetaProgreso(BuildContext context) {
    final tema = Theme.of(context);
    final est = context.estados;
    final total = _total;
    final completo = total > 0 && _escaneados >= total;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              textoPuntos(_escaneados, total),
              style: tema.textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: total == 0 ? 0 : _escaneados / total,
                minHeight: 12,
                color: completo ? est.ok : tema.colorScheme.primary,
                backgroundColor: est.neutroFondo,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tarjetaTiempo(BuildContext context) {
    final tema = Theme.of(context);
    final est = context.estados;
    final faltan = textoFaltanMinutos(_segundos, _minimo);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              faltan == null ? Icons.timer : Icons.timer_outlined,
              size: 36,
              color: faltan == null ? est.ok : tema.colorScheme.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    textoContador(_segundos, _minimo),
                    style: tema.textTheme.titleLarge?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    faltan ?? 'Tiempo mínimo cumplido',
                    style: TextStyle(
                      color: faltan == null ? est.ok : est.tarde,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _avisoMoverseCard(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Card(
      color: esquema.secondaryContainer,
      child: ListTile(
        leading: Icon(
          Icons.directions_walk,
          color: esquema.onSecondaryContainer,
        ),
        title: Text(
          'Muévete antes de escanear el siguiente',
          style: TextStyle(color: esquema.onSecondaryContainer),
        ),
      ),
    );
  }

  Widget _filaPunto(BuildContext context, PuntoProgreso p) {
    final est = context.estados;
    final cuando = p.escaneadoEn;
    return Card(
      child: ListTile(
        leading: p.escaneado
            ? Icon(Icons.check_circle, color: est.ok)
            : Icon(Icons.radio_button_unchecked, color: est.neutro),
        title: Text(p.nombre),
        subtitle: Text(
          p.escaneado
              ? (cuando == null
                    ? 'Escaneado'
                    : 'Escaneado a las ${horaHonduras(cuando)}')
              : 'Pendiente',
        ),
        trailing: Text('#${p.orden}'),
      ),
    );
  }

  Widget _barraAcciones(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_ocupado) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 4),
              Text(_progreso!, textAlign: TextAlign.center),
              const SizedBox(height: 8),
            ],
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(64),
                textStyle: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onPressed: _ocupado || _parada == null ? null : _escanear,
              icon: const Icon(Icons.qr_code_scanner, size: 28),
              label: const Text('Escanear siguiente punto'),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _ocupado || _parada == null ? null : _reportar,
                    icon: const Icon(Icons.edit_note),
                    label: const Text('Reportar novedad'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _ocupado || _parada == null ? null : _terminar,
                    icon: const Icon(Icons.flag_outlined),
                    label: const Text('Terminar ronda'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
