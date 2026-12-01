// lib/features/guardias/carnet_page.dart
// Carnet del guardia: foto, nombre, código, puesto y QR. El QR lleva SOLO el
// texto que devuelve generar_qr_carnet; el DNI nunca va en el QR ni en la
// tarjeta. Se puede compartir/imprimir como PNG y anular/reemitir.
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/errores.dart';
import '../monitoreo/comunes.dart';
import 'guardias_service.dart';
import 'guardias_widgets.dart';

class CarnetPage extends StatefulWidget {
  final String guardiaId;
  final bool recienCreado;

  const CarnetPage({
    super.key,
    required this.guardiaId,
    this.recienCreado = false,
  });

  @override
  State<CarnetPage> createState() => _CarnetPageState();
}

class _CarnetPageState extends State<CarnetPage> {
  final _servicio = const GuardiasService();
  final _tarjeta = GlobalKey();

  GuardiaResumen? _guardia;
  String? _qr;
  String? _error;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _error = null;
      _qr = null;
    });
    try {
      final d = await _servicio.detalle(widget.guardiaId);
      final qr = await _servicio.generarQrCarnet(widget.guardiaId);
      if (mounted) {
        setState(() {
          _guardia = d.guardia;
          _qr = qr;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    }
  }

  Future<void> _compartir() async {
    final g = _guardia;
    if (g == null) return;
    setState(() => _ocupado = true);
    try {
      final borde =
          _tarjeta.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final imagen = await borde.toImage(pixelRatio: 3);
      final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
      imagen.dispose();
      if (datos == null) {
        throw const AvisoUsuario('No se pudo crear la imagen.');
      }
      final nombre =
          'carnet_${g.codigoCarnet.isEmpty ? g.id : g.codigoCarnet}.png';
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              datos.buffer.asUint8List(),
              mimeType: 'image/png',
              name: nombre,
            ),
          ],
          fileNameOverrides: [nombre],
          subject: 'Carnet de ${g.nombre}',
        ),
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

  Future<void> _anular() async {
    final g = _guardia;
    if (g == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final esquema = Theme.of(ctx).colorScheme;
        return AlertDialog(
          icon: Icon(Icons.warning_amber, color: esquema.error, size: 40),
          title: const Text('Anular y reemitir carnet'),
          content: Text(
            'Se anulará el carnet actual de ${g.nombre} y se emitirá uno '
            'nuevo.\n\nEl carnet anterior (impreso o en foto) DEJA DE SERVIR: '
            'su QR ya no se aceptará al pasar lista. Hay que entregarle al '
            'guardia el carnet nuevo.',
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
              child: const Text('Anular y reemitir'),
            ),
          ],
        );
      },
    );
    if (ok != true || !mounted) return;
    setState(() => _ocupado = true);
    try {
      await _servicio.anularCarnet(g.id);
      await _cargar(); // nuevo código y nuevo QR
      if (mounted && _error == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Carnet reemitido. Este es el nuevo QR.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = _guardia;
    final qr = _qr;
    final listo = g != null && qr != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Carnet del guardia')),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (widget.recienCreado)
              const Card(
                child: ListTile(
                  leading: Icon(Icons.check_circle),
                  title: Text('Guardia registrado'),
                  subtitle: Text('Comparte o imprime su carnet.'),
                ),
              ),
            if (_error != null) CajaError(_error!, alReintentar: _cargar),
            if (!listo && _error == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (listo) ...[
              Center(
                child: RepaintBoundary(
                  key: _tarjeta,
                  child: TarjetaCarnet(guardia: g, qr: qr),
                ),
              ),
              if (!g.activo)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Center(child: ChipBaja()),
                ),
              const SizedBox(height: 16),
              if (_ocupado) const LinearProgressIndicator(),
              FilledButton.icon(
                onPressed: _ocupado ? null : _compartir,
                icon: const Icon(Icons.share),
                label: const Text('Compartir / Imprimir'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _ocupado || !g.activo ? null : _anular,
                icon: const Icon(Icons.autorenew),
                label: const Text('Anular y reemitir carnet'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// La tarjeta que se ve y se exporta a PNG. Fondo blanco para imprimir.
/// No recibe el DNI a propósito.
class TarjetaCarnet extends StatelessWidget {
  final GuardiaResumen guardia;
  final String qr;

  const TarjetaCarnet({super.key, required this.guardia, required this.qr});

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
              'CARNET DE GUARDIA',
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
                FotoGuardia(
                  ruta: guardia.fotoRuta,
                  nombre: guardia.nombre,
                  tamano: 120,
                  redonda: false,
                ),
                const SizedBox(height: 12),
                Text(
                  guardia.nombre,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: negro,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  guardia.codigoCarnet.isEmpty
                      ? 'Código pendiente'
                      : guardia.codigoCarnet,
                  style: const TextStyle(
                    color: azul,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  guardia.puesto ?? 'Sin puesto vigente',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: negro),
                ),
                const SizedBox(height: 12),
                QrImageView(
                  data: qr,
                  size: 200,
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
