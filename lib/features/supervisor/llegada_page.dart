// lib/features/supervisor/llegada_page.dart
// "Registrar llegada": 1) ubicación GPS, 2) escanear QR del puesto,
// 3) enviar al servidor. La app NO valida distancia ni QR: el servidor decide
// y su mensaje de error se muestra tal cual.
// Al tener éxito, cierra la pantalla devolviendo el id de la visita.
import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/errores.dart';
import 'ruta_service.dart';

class LlegadaPage extends StatefulWidget {
  final Parada parada;

  const LlegadaPage({super.key, required this.parada});

  @override
  State<LlegadaPage> createState() => _LlegadaPageState();
}

class _LlegadaPageState extends State<LlegadaPage> {
  final _servicio = const RutaService();

  // Paso 1: ubicación
  Position? _posicion;
  bool _buscandoUbicacion = false;
  String? _errorUbicacion;

  // Paso 2: QR
  MobileScannerController? _escaner; // no nulo solo mientras se escanea
  String? _codigoQr;

  // Paso 3: envío
  bool _enviando = false;
  String? _errorEnvio;

  @override
  void initState() {
    super.initState();
    _tomarUbicacion();
  }

  @override
  void dispose() {
    _escaner?.dispose();
    super.dispose();
  }

  // ---------- Paso 1 ----------

  Future<Position> _obtenerPosicion() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const AvisoUsuario('Activa el GPS (ubicación) del celular.');
    }
    var permiso = await Geolocator.checkPermission();
    if (permiso == LocationPermission.denied) {
      permiso = await Geolocator.requestPermission();
    }
    if (permiso == LocationPermission.denied) {
      throw const AvisoUsuario(
        'Sin permiso de ubicación no se puede registrar la llegada.',
      );
    }
    if (permiso == LocationPermission.deniedForever) {
      throw const AvisoUsuario(
        'El permiso de ubicación está bloqueado. Actívalo en Ajustes del celular.',
      );
    }
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 25),
        ),
      );
    } on TimeoutException {
      throw const AvisoUsuario(
        'No se pudo obtener la ubicación a tiempo. Sal a un lugar abierto e '
        'intenta de nuevo.',
      );
    }
  }

  Future<void> _tomarUbicacion() async {
    setState(() {
      _buscandoUbicacion = true;
      _errorUbicacion = null;
      _posicion = null;
      _errorEnvio = null;
    });
    try {
      final pos = await _obtenerPosicion();
      if (!mounted) return;
      if (pos.isMocked) {
        setState(() => _errorUbicacion = 'Se detectó ubicación falsa');
      } else {
        setState(() => _posicion = pos);
      }
    } catch (e) {
      if (mounted) setState(() => _errorUbicacion = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _buscandoUbicacion = false);
    }
  }

  // ---------- Paso 2 ----------

  void _empezarEscaneo() {
    _escaner?.dispose();
    setState(() {
      _codigoQr = null;
      _errorEnvio = null;
      _escaner = MobileScannerController(
        formats: const [BarcodeFormat.qrCode],
        detectionSpeed: DetectionSpeed.noDuplicates,
      );
    });
  }

  void _alDetectar(BarcodeCapture captura) {
    if (_codigoQr != null || _escaner == null) return; // una sola lectura
    for (final b in captura.barcodes) {
      final texto = b.rawValue;
      if (texto != null && texto.isNotEmpty) {
        final escaner = _escaner;
        setState(() {
          _codigoQr = texto; // se envía tal cual al servidor
          _escaner = null;
        });
        escaner?.dispose();
        return;
      }
    }
  }

  void _cancelarEscaneo() {
    final escaner = _escaner;
    setState(() => _escaner = null);
    escaner?.dispose();
  }

  // ---------- Paso 3 ----------

  Future<void> _enviar() async {
    final pos = _posicion;
    final qr = _codigoQr;
    if (pos == null || qr == null) return;
    setState(() {
      _enviando = true;
      _errorEnvio = null;
    });
    try {
      final visitaId = await _servicio.registrarLlegada(
        puestoId: widget.parada.puestoId,
        latitud: pos.latitude,
        longitud: pos.longitude,
        codigoQr: qr,
      );
      if (mounted) Navigator.of(context).pop(visitaId);
    } catch (e) {
      if (mounted) setState(() => _errorEnvio = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  // ---------- Interfaz ----------

  @override
  Widget build(BuildContext context) {
    final puedeEnviar =
        _posicion != null &&
        _codigoQr != null &&
        !_enviando &&
        _escaner == null;
    return Scaffold(
      appBar: AppBar(title: const Text('Registrar llegada')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            widget.parada.puestoNombre,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 16),
          _pasoUbicacion(context),
          const SizedBox(height: 12),
          _pasoQr(context),
          if (_errorEnvio != null) ...[
            const SizedBox(height: 16),
            _cajaError(context, _errorEnvio!),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            onPressed: puedeEnviar ? _enviar : null,
            child: _enviando
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Registrar llegada'),
          ),
        ),
      ),
    );
  }

  Widget _pasoUbicacion(BuildContext context) {
    final pos = _posicion;
    Widget estado;
    if (_buscandoUbicacion) {
      estado = const Row(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: 12),
          Text('Obteniendo ubicación…'),
        ],
      );
    } else if (_errorUbicacion != null) {
      estado = _cajaError(context, _errorUbicacion!);
    } else if (pos != null) {
      estado = Text('Ubicación lista. Precisión: ±${pos.accuracy.round()} m');
    } else {
      estado = const SizedBox.shrink();
    }

    return _Paso(
      numero: 1,
      titulo: 'Ubicación',
      listo: pos != null,
      children: [
        estado,
        if (!_buscandoUbicacion) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _enviando ? null : _tomarUbicacion,
            icon: const Icon(Icons.my_location),
            label: Text(
              pos == null ? 'Intentar de nuevo' : 'Actualizar ubicación',
            ),
          ),
        ],
      ],
    );
  }

  Widget _pasoQr(BuildContext context) {
    final habilitado = _posicion != null && !_enviando;
    final escaner = _escaner;
    return _Paso(
      numero: 2,
      titulo: 'QR del puesto',
      listo: _codigoQr != null,
      children: [
        if (escaner != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 280,
              child: MobileScanner(
                controller: escaner,
                onDetect: _alDetectar,
                errorBuilder: (context, error) => _errorCamara(context, error),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text('Apunta la cámara al QR del puesto.'),
          TextButton(
            onPressed: _cancelarEscaneo,
            child: const Text('Cancelar'),
          ),
        ] else if (_codigoQr != null) ...[
          const Text('QR leído.'),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: habilitado ? _empezarEscaneo : null,
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Escanear de nuevo'),
          ),
        ] else ...[
          if (_posicion == null) const Text('Primero obtén la ubicación.'),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: habilitado ? _empezarEscaneo : null,
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Escanear QR'),
          ),
        ],
      ],
    );
  }

  Widget _errorCamara(BuildContext context, MobileScannerException error) {
    final texto = error.errorCode == MobileScannerErrorCode.permissionDenied
        ? 'Sin permiso de cámara. Actívalo en Ajustes del celular.'
        : 'No se pudo abrir la cámara.';
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            texto,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ),
    );
  }

  Widget _cajaError(BuildContext context, String texto) {
    final esquema = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: esquema.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(texto, style: TextStyle(color: esquema.onErrorContainer)),
    );
  }
}

class _Paso extends StatelessWidget {
  final int numero;
  final String titulo;
  final bool listo;
  final List<Widget> children;

  const _Paso({
    required this.numero,
    required this.titulo,
    required this.listo,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: listo
                      ? esquema.primary
                      : esquema.surfaceContainerHighest,
                  foregroundColor: listo
                      ? esquema.onPrimary
                      : esquema.onSurfaceVariant,
                  child: listo
                      ? const Icon(Icons.check, size: 16)
                      : Text('$numero'),
                ),
                const SizedBox(width: 10),
                Text(titulo, style: Theme.of(context).textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      ),
    );
  }
}
