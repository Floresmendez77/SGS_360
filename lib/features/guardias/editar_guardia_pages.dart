// lib/features/guardias/editar_guardia_pages.dart
// Edición de un guardia: datos (nombre, DNI, foto nueva), turno vigente y
// cambio de puesto. Todo por funciones del servidor.
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/responsivo.dart';
import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/plataforma.dart';
import '../monitoreo/comunes.dart';
import '../supervisor/foto_en_vivo.dart';
import 'guardias_logica.dart';
import 'guardias_service.dart';
import 'guardias_widgets.dart';

/// Mensaje del servidor al reasignar con asistencias ya registradas.
const _textoAsistenciasDesde = 'Ya hay asistencias registradas desde esa fecha';

/// Agrega la indicación de elegir otra fecha cuando el servidor rechaza el
/// cambio de puesto por asistencias ya registradas.
String mensajeReasignar(String mensaje) =>
    mensaje.contains(_textoAsistenciasDesde)
    ? '$_textoAsistenciasDesde. Elige una fecha "desde" posterior.'
    : mensaje;

Widget _botonGuardar(bool guardando, VoidCallback alGuardar, String texto) =>
    FilledButton.icon(
      onPressed: guardando ? null : alGuardar,
      icon: const Icon(Icons.save),
      label: Text(texto),
    );

// ---------- Datos ----------

class EditarDatosPage extends StatefulWidget {
  final GuardiaDetalle detalle;

  const EditarDatosPage({super.key, required this.detalle});

  @override
  State<EditarDatosPage> createState() => _EditarDatosPageState();
}

class _EditarDatosPageState extends State<EditarDatosPage> {
  final _servicio = const GuardiasService();
  late final _nombre = TextEditingController(
    text: widget.detalle.guardia.nombre,
  );
  late final _dni = TextEditingController(
    text: widget.detalle.dni == null ? '' : dniConGuiones(widget.detalle.dni!),
  );
  Uint8List? _foto;
  String? _rutaSubida; // foto nueva ya subida: no se vuelve a subir
  String? _errorNombre;
  String? _errorDni;
  String? _errorEnvio;
  bool _guardando = false;

  bool get _veDni => widget.detalle.dni != null;

  @override
  void dispose() {
    _nombre.dispose();
    _dni.dispose();
    super.dispose();
  }

  Future<void> _tomarFoto() async {
    try {
      final bytes = await tomarFotoEnVivo();
      if (bytes != null && mounted) {
        setState(() {
          _foto = bytes;
          _rutaSubida = null; // foto distinta = ruta distinta
        });
      }
    } catch (e) {
      if (mounted) setState(() => _errorEnvio = mensajeDeError(e));
    }
  }

  Future<void> _guardar() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _errorNombre = validarNombre(_nombre.text);
      _errorDni = _veDni ? validarDni(_dni.text) : null;
      _errorEnvio = null;
    });
    if (_errorNombre != null || _errorDni != null) return;
    final g = widget.detalle.guardia;
    final dniNuevo = _veDni ? normalizarDni(_dni.text) : null;
    setState(() => _guardando = true);
    try {
      String? ruta = _rutaSubida;
      if (_foto != null && ruta == null) {
        final empresaId = await _servicio.empresaIdActual();
        ruta = rutaFotoNueva(
          empresaId: empresaId,
          guardiaId: g.id,
          sufijo: sufijoFotoNueva(DateTime.now()),
        );
        try {
          await _servicio.subirFoto(ruta, _foto!);
        } catch (e) {
          throw AvisoUsuario('No se pudo subir la foto: ${mensajeDeError(e)}');
        }
        if (mounted) setState(() => _rutaSubida = ruta);
      }
      await _servicio.editarGuardia(
        guardiaId: g.id,
        nombre: limpiarNombre(_nombre.text),
        dni: dniNuevo == widget.detalle.dni ? null : dniNuevo,
        fotoRuta: ruta,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _errorEnvio = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.detalle.guardia;
    return Scaffold(
      appBar: AppBar(title: const Text('Editar datos')),
      body: AnchoFormulario(
        child: AbsorbPointer(
          absorbing: _guardando,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  if (_foto != null)
                    FotoTomada(_foto!)
                  else
                    FotoGuardia(
                      ruta: g.fotoRuta,
                      nombre: g.nombre,
                      tamano: 96,
                      redonda: false,
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _rutaSubida != null
                        ? const Text('Foto nueva ya subida.')
                        : OutlinedButton.icon(
                            onPressed: _tomarFoto,
                            icon: Icon(iconoBotonFoto),
                            label: Text(
                              hayCamaraEnVivo && _foto == null
                                  ? 'Tomar foto nueva'
                                  : textoBotonFoto(repetir: _foto != null),
                            ),
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _nombre,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Nombre completo',
                  border: const OutlineInputBorder(),
                  errorText: _errorNombre,
                ),
              ),
              if (_veDni) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _dni,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'DNI (13 dígitos)',
                    border: const OutlineInputBorder(),
                    errorText: _errorDni,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              if (_errorEnvio != null) CajaError(_errorEnvio!),
              if (_guardando) const LinearProgressIndicator(),
              const SizedBox(height: 8),
              _botonGuardar(_guardando, _guardar, 'Guardar cambios'),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- Turno ----------

class EditarTurnoPage extends StatefulWidget {
  final String nombre;
  final Turno turno;

  const EditarTurnoPage({super.key, required this.nombre, required this.turno});

  @override
  State<EditarTurnoPage> createState() => _EditarTurnoPageState();
}

class _EditarTurnoPageState extends State<EditarTurnoPage> {
  final _servicio = const GuardiasService();
  late String _entrada = widget.turno.horaEntrada;
  late String _salida = widget.turno.horaSalida;
  late Set<int> _dias = widget.turno.diasLibres.toSet();
  String? _errorHoras;
  String? _errorDias;
  String? _errorEnvio;
  bool _guardando = false;

  Future<void> _guardar() async {
    setState(() {
      _errorHoras = validarHoras(_entrada, _salida);
      _errorDias = validarDiasLibres(_dias);
      _errorEnvio = null;
    });
    if (_errorHoras != null || _errorDias != null) return;
    setState(() => _guardando = true);
    try {
      await _servicio.editarTurno(
        asignacionId: widget.turno.asignacionId,
        horaEntrada: _entrada,
        horaSalida: _salida,
        diasLibres: diasLibresParaEnviar(_dias),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _errorEnvio = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Editar turno')),
      body: AnchoFormulario(
        child: AbsorbPointer(
          absorbing: _guardando,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                '${widget.nombre} · ${widget.turno.puesto}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              SelectorTurno(
                entrada: _entrada,
                salida: _salida,
                diasLibres: _dias,
                alCambiarEntrada: (h) => setState(() => _entrada = h),
                alCambiarSalida: (h) => setState(() => _salida = h),
                alCambiarDias: (d) => setState(() => _dias = d),
                errorHoras: _errorHoras,
                errorDias: _errorDias,
              ),
              const SizedBox(height: 16),
              if (_errorEnvio != null) CajaError(_errorEnvio!),
              if (_guardando) const LinearProgressIndicator(),
              const SizedBox(height: 8),
              _botonGuardar(_guardando, _guardar, 'Guardar turno'),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- Cambio de puesto ----------

class CambiarPuestoPage extends StatefulWidget {
  final String guardiaId;
  final String nombre;
  final Turno? actual;

  const CambiarPuestoPage({
    super.key,
    required this.guardiaId,
    required this.nombre,
    required this.actual,
  });

  @override
  State<CambiarPuestoPage> createState() => _CambiarPuestoPageState();
}

class _CambiarPuestoPageState extends State<CambiarPuestoPage> {
  final _servicio = const GuardiasService();
  final String _hoy = hoyHonduras();
  late String _desde = sumarDias(_hoy, 1);
  List<Puesto>? _puestos;
  String? _errorPuestos;
  String? _puestoId;
  late String? _entrada = widget.actual?.horaEntrada;
  late String? _salida = widget.actual?.horaSalida;
  late Set<int> _dias = widget.actual?.diasLibres.toSet() ?? {};
  String? _errorPuesto;
  String? _errorHoras;
  String? _errorDias;
  String? _errorFecha;
  String? _errorEnvio;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _cargarPuestos();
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

  Future<void> _guardar() async {
    setState(() {
      _errorPuesto = _puestoId == null ? 'Elige el puesto nuevo.' : null;
      _errorHoras = validarHoras(_entrada, _salida);
      _errorDias = validarDiasLibres(_dias);
      _errorFecha = validarFechaInicio(_desde, _hoy);
      _errorEnvio = null;
    });
    if (_errorPuesto != null ||
        _errorHoras != null ||
        _errorDias != null ||
        _errorFecha != null) {
      return;
    }
    final puesto = _puestos!.firstWhere((p) => p.id == _puestoId).nombre;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cambiar de puesto'),
        content: Text(
          '${widget.nombre} pasará a "$puesto" desde el '
          '${fechaCorta(_desde)}, con turno ${horaCorta(_entrada!)} a '
          '${horaCorta(_salida!)}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _guardando = true);
    try {
      await _servicio.reasignarGuardia(
        guardiaId: widget.guardiaId,
        puestoId: _puestoId!,
        horaEntrada: _entrada!,
        horaSalida: _salida!,
        diasLibres: diasLibresParaEnviar(_dias),
        desde: _desde,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _errorEnvio = mensajeReasignar(mensajeDeError(e)));
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final puestos = _puestos;
    return Scaffold(
      appBar: AppBar(title: const Text('Cambiar de puesto')),
      body: AnchoFormulario(
        child: AbsorbPointer(
          absorbing: _guardando,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                widget.actual == null
                    ? '${widget.nombre} · sin puesto vigente'
                    : '${widget.nombre} · ahora en ${widget.actual!.puesto}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              if (_errorPuestos != null)
                CajaError(_errorPuestos!, alReintentar: _cargarPuestos)
              else if (puestos == null)
                const LinearProgressIndicator()
              else
                DropdownButtonFormField<String>(
                  initialValue: _puestoId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Puesto nuevo',
                    border: const OutlineInputBorder(),
                    errorText: _errorPuesto,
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
                diasLibres: _dias,
                alCambiarEntrada: (h) => setState(() => _entrada = h),
                alCambiarSalida: (h) => setState(() => _salida = h),
                alCambiarDias: (d) => setState(() => _dias = d),
                errorHoras: _errorHoras,
                errorDias: _errorDias,
              ),
              const SizedBox(height: 16),
              SelectorFechaInicio(
                etiqueta: 'Desde',
                fecha: _desde,
                hoy: _hoy,
                alCambiar: (f) => setState(() => _desde = f),
                error: _errorFecha,
              ),
              const SizedBox(height: 16),
              if (_errorEnvio != null) CajaError(_errorEnvio!),
              if (_guardando) const LinearProgressIndicator(),
              const SizedBox(height: 8),
              _botonGuardar(_guardando, _guardar, 'Cambiar de puesto'),
            ],
          ),
        ),
      ),
    );
  }
}
