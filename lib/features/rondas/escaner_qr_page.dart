// lib/features/rondas/escaner_qr_page.dart
// Escáner de un QR (del puesto o de un punto de control). NO se verifica en
// la app: el texto se devuelve tal cual (o null si se cancela) y lo valida
// el servidor.
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class EscanerQrPage extends StatefulWidget {
  final String titulo;
  final String instruccion;

  const EscanerQrPage({
    super.key,
    required this.titulo,
    required this.instruccion,
  });

  @override
  State<EscanerQrPage> createState() => _EscanerQrPageState();
}

class _EscanerQrPageState extends State<EscanerQrPage> {
  final _escaner = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _leido = false;

  @override
  void dispose() {
    _escaner.dispose();
    super.dispose();
  }

  void _alDetectar(BarcodeCapture captura) {
    if (_leido) return; // una sola lectura
    for (final b in captura.barcodes) {
      final texto = b.rawValue;
      if (texto != null && texto.isNotEmpty) {
        _leido = true;
        Navigator.of(context).pop(texto);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.titulo)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(widget.instruccion, textAlign: TextAlign.center),
          ),
          Expanded(
            child: MobileScanner(
              controller: _escaner,
              onDetect: _alDetectar,
              errorBuilder: (context, error) => _errorCamara(error),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancelar'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _errorCamara(MobileScannerException error) {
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
}
