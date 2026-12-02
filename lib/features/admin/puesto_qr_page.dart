// lib/features/admin/puesto_qr_page.dart
// QR del puesto (puesto_qr) en grande con su nombre, "Compartir / Imprimir"
// como PNG y "Regenerar QR" (regenerar_qr_puesto) con confirmación: el QR
// impreso deja de funcionar. El QR lleva el texto TAL CUAL del servidor.
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/errores.dart';
import '../monitoreo/comunes.dart';
import '../rondas/rondas_widgets.dart'
    show compartirComoPng, nombreArchivoSeguro;
import 'admin_service.dart';

class PuestoQrPage extends StatefulWidget {
  final String puestoId;
  final String puestoNombre;

  const PuestoQrPage({
    super.key,
    required this.puestoId,
    required this.puestoNombre,
  });

  @override
  State<PuestoQrPage> createState() => _PuestoQrPageState();
}

class _PuestoQrPageState extends State<PuestoQrPage> {
  final _servicio = const AdminService();
  final _clave = GlobalKey();
  String? _qr;
  bool _cargando = true;
  bool _ocupado = false;
  String? _error;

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
      final q = await _servicio.qr(widget.puestoId);
      if (mounted) setState(() => _qr = q);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _compartir() async {
    setState(() => _ocupado = true);
    try {
      await compartirComoPng(
        clave: _clave,
        nombreArchivo:
            'qr_puesto_${nombreArchivoSeguro(widget.puestoNombre)}.png',
        asunto: 'QR del puesto ${widget.puestoNombre}',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo compartir: ${mensajeDeError(e)}')),
        );
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _regenerar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.warning_amber),
        title: const Text('Regenerar QR'),
        content: Text(
          'Se creará un QR nuevo para ${widget.puestoNombre}.\n\n'
          'El QR impreso dejará de funcionar: hay que imprimir y colocar el '
          'nuevo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Regenerar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _ocupado = true);
    try {
      final q = await _servicio.regenerarQr(widget.puestoId);
      if (!mounted) return;
      setState(() => _qr = q);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('QR regenerado. Este es el nuevo.')),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(mensajeDeError(e))));
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final contenido = contenidoQrPuesto(_qr);
    return Scaffold(
      appBar: AppBar(title: const Text('QR del puesto')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_cargando) const LinearProgressIndicator(),
          if (_error != null) CajaError(_error!, alReintentar: _cargar),
          if (!_cargando && _error == null && contenido == null)
            const CajaError('El servidor no devolvió el QR de este puesto.'),
          if (contenido != null) ...[
            Center(
              child: RepaintBoundary(
                key: _clave,
                child: TarjetaQrPuesto(
                  nombre: widget.puestoNombre,
                  qr: contenido,
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_ocupado) const LinearProgressIndicator(),
            FilledButton.icon(
              onPressed: _ocupado ? null : _compartir,
              icon: const Icon(Icons.share),
              label: const Text('Compartir / Imprimir'),
            ),
          ],
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _ocupado || _cargando ? null : _regenerar,
            icon: const Icon(Icons.autorenew),
            label: const Text('Regenerar QR'),
          ),
        ],
      ),
    );
  }
}

/// Lo que se ve y se exporta a PNG. Fondo blanco para imprimir.
class TarjetaQrPuesto extends StatelessWidget {
  final String nombre;
  final String qr;

  const TarjetaQrPuesto({super.key, required this.nombre, required this.qr});

  @override
  Widget build(BuildContext context) {
    const azul = Color(0xFF0B3D91);
    const negro = Color(0xFF1B1B1F);
    return Container(
      width: 320,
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
              'QR DEL PUESTO',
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
                  nombre,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: negro,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                QrImageView(
                  data: qr,
                  size: 240,
                  backgroundColor: Colors.white,
                  errorStateBuilder: (_, _) => const Text(
                    'No se pudo dibujar el QR.',
                    style: TextStyle(color: negro),
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Escanear al llegar al puesto',
                  style: TextStyle(color: negro, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
