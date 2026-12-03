// lib/features/guardias/nuevo_guardia_page.dart
// Alta de guardia. Orden al guardar:
//  a) el uuid del guardia se genera en la app (una sola vez por pantalla);
//  b) se sube la foto a "guardias" en "<empresa_id>/<uuid>.jpg" (sin upsert);
//  c) se llama crear_guardia con ese mismo uuid;
//  d) si b) salió bien y c) falló, se corrige el dato y se vuelve a Guardar
//     con el MISMO uuid y SIN volver a subir la foto.
// Al terminar se abre el carnet.
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/responsivo.dart';
import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../monitoreo/comunes.dart';
import '../supervisor/foto_en_vivo.dart';
import 'carnet_page.dart';
import 'guardias_logica.dart';
import 'guardias_service.dart';
import 'guardias_widgets.dart';

class NuevoGuardiaPage extends StatefulWidget {
  const NuevoGuardiaPage({super.key});

  @override
  State<NuevoGuardiaPage> createState() => _NuevoGuardiaPageState();
}

class _NuevoGuardiaPageState extends State<NuevoGuardiaPage> {
  final _servicio = const GuardiasService();
  final _nombre = TextEditingController();
  final _dni = TextEditingController();

  /// a) uuid del guardia, fijo mientras esta pantalla esté abierta.
  final String _id = const Uuid().v4();
  final String _hoy = hoyHonduras();

  List<Puesto>? _puestos;
  String? _errorPuestos;

  String? _puestoId;
  String? _entrada;
  String? _salida;
  Set<int> _diasLibres = {};
  late String _fechaInicio = _hoy;
  Uint8List? _foto;

  /// Ruta ya subida al bucket (después de b). No se vuelve a subir.
  String? _rutaSubida;

  Map<String, String> _errores = const {};
  String? _errorEnvio;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _cargarPuestos();
  }

  @override
  void dispose() {
    _nombre.dispose();
    _dni.dispose();
    super.dispose();
  }

  Future<void> _cargarPuestos() async {
    setState(() => _errorPuestos = null);
    try {
      final p = await _servicio.puestosActivos();
      if (mounted) setState(() => _puestos = p);
    } catch (e) {
      if (mounted) setState(() => _errorPuestos = mensajeDeError(e));
    }
  }

  Future<void> _tomarFoto() async {
    try {
      final bytes = await tomarFotoEnVivo();
      if (bytes != null && mounted) setState(() => _foto = bytes);
    } catch (e) {
      if (mounted) setState(() => _errorEnvio = mensajeDeError(e));
    }
  }

  Future<void> _guardar() async {
    FocusScope.of(context).unfocus();
    final errores = validarNuevoGuardia(
      nombre: _nombre.text,
      dni: _dni.text,
      puestoId: _puestoId,
      entrada: _entrada,
      salida: _salida,
      diasLibres: _diasLibres,
      fechaInicio: _fechaInicio,
      hoy: _hoy,
      tieneFoto: _foto != null || _rutaSubida != null,
    );
    setState(() {
      _errores = errores;
      _errorEnvio = errores.isEmpty ? null : 'Revisa los datos marcados.';
    });
    if (errores.isNotEmpty) return;

    setState(() => _guardando = true);
    try {
      // b) Subir la foto (solo si todavía no se subió).
      if (_rutaSubida == null) {
        final empresaId = await _servicio.empresaIdActual();
        final ruta = rutaFotoAlta(empresaId: empresaId, guardiaId: _id);
        try {
          await _servicio.subirFoto(ruta, _foto!);
        } catch (e) {
          throw AvisoUsuario('No se pudo subir la foto: ${mensajeDeError(e)}');
        }
        if (mounted) setState(() => _rutaSubida = ruta);
      }
      // c) Crear el guardia con el mismo uuid.
      await _servicio.crearGuardia(
        id: _id,
        nombre: limpiarNombre(_nombre.text),
        dni: normalizarDni(_dni.text),
        puestoId: _puestoId!,
        horaEntrada: _entrada!,
        horaSalida: _salida!,
        diasLibres: diasLibresParaEnviar(_diasLibres),
        fechaInicio: _fechaInicio,
      );
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => CarnetPage(guardiaId: _id, recienCreado: true),
        ),
      );
    } catch (e) {
      // d) Si la foto ya quedó subida, se conserva y solo se corrige el dato.
      if (mounted) setState(() => _errorEnvio = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final puestos = _puestos;
    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo guardia')),
      body: AnchoFormulario(
        child: AbsorbPointer(
          absorbing: _guardando,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _seccionFoto(tema),
              const SizedBox(height: 16),
              TextField(
                controller: _nombre,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Nombre completo',
                  border: const OutlineInputBorder(),
                  errorText: _errores['nombre'],
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _dni,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'DNI (13 dígitos, con o sin guiones)',
                  hintText: '0801-1990-12345',
                  border: const OutlineInputBorder(),
                  errorText: _errores['dni'],
                ),
              ),
              const SizedBox(height: 12),
              if (_errorPuestos != null)
                CajaError(_errorPuestos!, alReintentar: _cargarPuestos)
              else if (puestos == null)
                const LinearProgressIndicator()
              else
                DropdownButtonFormField<String>(
                  initialValue: _puestoId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Puesto',
                    border: const OutlineInputBorder(),
                    errorText: _errores['puesto'],
                    helperText: puestos.isEmpty
                        ? 'No hay puestos activos en la empresa.'
                        : null,
                  ),
                  items: [
                    for (final p in puestos)
                      DropdownMenuItem(value: p.id, child: Text(p.nombre)),
                  ],
                  onChanged: (v) => setState(() => _puestoId = v),
                ),
              const SizedBox(height: 16),
              SelectorTurno(
                entrada: _entrada,
                salida: _salida,
                diasLibres: _diasLibres,
                alCambiarEntrada: (h) => setState(() => _entrada = h),
                alCambiarSalida: (h) => setState(() => _salida = h),
                alCambiarDias: (d) => setState(() => _diasLibres = d),
                errorHoras: _errores['horas'],
                errorDias: _errores['dias'],
              ),
              const SizedBox(height: 16),
              SelectorFechaInicio(
                etiqueta: 'Fecha de inicio',
                fecha: _fechaInicio,
                hoy: _hoy,
                alCambiar: (f) => setState(() => _fechaInicio = f),
                error: _errores['fecha'],
              ),
              const SizedBox(height: 16),
              if (_errorEnvio != null) CajaError(_errorEnvio!),
              if (_guardando) const LinearProgressIndicator(),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _guardando ? null : _guardar,
                icon: const Icon(Icons.save),
                label: const Text('Guardar'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _seccionFoto(ThemeData tema) {
    final foto = _foto;
    final subida = _rutaSubida != null;
    return Row(
      children: [
        if (foto != null)
          FotoTomada(foto)
        else
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: tema.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.person, size: 48),
          ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (subida)
                const Text(
                  'Foto ya subida. Si corriges algún dato y vuelves a '
                  'guardar, se usa esta misma foto.',
                )
              else
                OutlinedButton.icon(
                  onPressed: _tomarFoto,
                  icon: Icon(iconoBotonFoto),
                  label: Text(textoBotonFoto(repetir: foto != null)),
                ),
              if (_errores['foto'] != null)
                Text(
                  _errores['foto']!,
                  style: TextStyle(color: tema.colorScheme.error),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
