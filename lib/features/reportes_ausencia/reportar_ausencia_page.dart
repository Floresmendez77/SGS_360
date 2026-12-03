// lib/features/reportes_ausencia/reportar_ausencia_page.dart
// "Reportar incapacidad o fallecimiento" (supervisor, jefe_regional,
// monitoreo y jefe_operaciones).
// - Incapacidad: clínica, "Es una clínica privada" (obligatorio), referencia
//   médica y fechas.
// - Fallecimiento de familiar: parentesco, nombre del fallecido, número de
//   identidad de 13 dígitos y fechas.
// - Foto obligatoria del documento con la cámara. Se genera el id (uuid v4),
//   se sube la foto a 'documentos' en <empresa_id>/<id>.jpg y luego se llama
//   reportar_ausencia_guardia con ese mismo id. Si el servidor rechaza el
//   reporte, al reintentar no se vuelve a subir la misma foto.
// Si no se recibe el guardia, se elige con un buscador. Al enviar cierra
// devolviendo true.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/responsivo.dart';
import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../guardias/guardias_service.dart';
import '../guardias/guardias_tab.dart' show coincideGuardia;
import '../monitoreo/comunes.dart';
import '../supervisor/foto_en_vivo.dart';
import 'reportes_ausencia_service.dart';
import 'reportes_ausencia_widgets.dart';

class ReportarAusenciaPage extends StatefulWidget {
  final String? guardiaId;
  final String? guardiaNombre;

  const ReportarAusenciaPage({super.key, this.guardiaId, this.guardiaNombre});

  @override
  State<ReportarAusenciaPage> createState() => _ReportarAusenciaPageState();
}

class _ReportarAusenciaPageState extends State<ReportarAusenciaPage> {
  final _servicio = const ReportesAusenciaService();
  late final String _id = _servicio.nuevoId();
  late final String _hoy = hoyHonduras();

  final _busqueda = TextEditingController();
  final _clinica = TextEditingController();
  final _referencia = TextEditingController();
  final _fallecido = TextEditingController();
  final _dni = TextEditingController();
  final _detalle = TextEditingController();

  // Guardia elegido.
  late String? _guardiaId = widget.guardiaId;
  late String? _guardiaNombre = widget.guardiaNombre;
  List<GuardiaResumen> _guardias = [];
  bool _cargandoGuardias = false;
  String? _errorGuardias;

  String _tipo = 'incapacidad';
  bool _privada = false;
  String? _parentesco;
  late String _desde = _hoy;
  late String _hasta = _hoy;

  Uint8List? _foto;
  String? _rutaSubida; // ruta ya subida de la foto actual

  Map<String, String> _errores = {};
  String? _errorEnvio;
  bool _enviando = false;
  String? _progreso;

  @override
  void initState() {
    super.initState();
    for (final c in [_busqueda, _dni]) {
      c.addListener(() => setState(() {}));
    }
    if (_guardiaId == null) _cargarGuardias();
  }

  @override
  void dispose() {
    for (final c in [
      _busqueda,
      _clinica,
      _referencia,
      _fallecido,
      _dni,
      _detalle,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cargarGuardias() async {
    setState(() {
      _cargandoGuardias = true;
      _errorGuardias = null;
    });
    try {
      final l = await const GuardiasService().listar();
      if (mounted) setState(() => _guardias = l);
    } catch (e) {
      if (mounted) setState(() => _errorGuardias = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargandoGuardias = false);
    }
  }

  DatosReporte get _datos => DatosReporte(
    tipo: _tipo,
    clinica: _clinica.text,
    clinicaPrivada: _privada,
    referencia: _referencia.text,
    parentesco: _parentesco,
    fallecidoNombre: _fallecido.text,
    fallecidoDni: _dni.text,
    desde: _desde,
    hasta: _hasta,
    tieneFoto: _foto != null,
  );

  Future<void> _elegirFecha({required bool desde}) async {
    final hoy = DateTime.parse(_hoy);
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(desde ? _desde : _hasta),
      firstDate: hoy.subtract(const Duration(days: maxDiasAtrasReporte)),
      lastDate: hoy.add(const Duration(days: maxDiasIncapacidadReporte)),
      helpText: desde ? 'Desde' : 'Hasta',
    );
    if (d == null || !mounted) return;
    final t = textoDeFecha(d);
    setState(() {
      if (desde) {
        _desde = t;
        if (_hasta.compareTo(t) < 0) _hasta = t;
      } else {
        _hasta = t;
      }
      _errores.remove('fechas');
    });
  }

  Future<void> _tomarFoto() async {
    try {
      final bytes = await tomarFotoEnVivo();
      if (bytes == null || !mounted) return;
      setState(() {
        _foto = bytes;
        _rutaSubida = null;
        _errores.remove('foto');
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(mensajeDeError(e))));
      }
    }
  }

  Future<void> _enviar() async {
    final datos = _datos;
    final errores = validarReporte(datos, hoy: _hoy);
    setState(() {
      _errores = errores;
      _errorEnvio = _guardiaId == null
          ? 'Elige un guardia.'
          : errores.isEmpty
          ? null
          : 'Revisa los datos marcados.';
    });
    if (_errorEnvio != null) return;
    setState(() => _enviando = true);
    try {
      var ruta = _rutaSubida;
      if (ruta == null) {
        setState(() => _progreso = 'Subiendo la foto del documento…');
        ruta = await _servicio.subirDocumento(_id, _foto!);
        _rutaSubida = ruta;
      }
      setState(() => _progreso = 'Enviando el reporte…');
      await _servicio.reportar(
        id: _id,
        guardiaId: _guardiaId!,
        d: datos,
        documentoRuta: ruta,
        detalle: _detalle.text,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _errorEnvio = mensajeDeError(e));
    } finally {
      if (mounted) {
        setState(() {
          _enviando = false;
          _progreso = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final dias =
        DateTime.parse(_hasta).difference(DateTime.parse(_desde)).inDays + 1;
    return Scaffold(
      appBar: AppBar(title: const Text('Reportar incapacidad o fallecimiento')),
      body: AnchoFormulario(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_guardiaId != null)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.person),
                  title: Text(_guardiaNombre ?? 'Guardia'),
                  trailing: widget.guardiaId == null
                      ? IconButton(
                          tooltip: 'Cambiar guardia',
                          icon: const Icon(Icons.close),
                          onPressed: _enviando
                              ? null
                              : () => setState(() {
                                  _guardiaId = null;
                                  _guardiaNombre = null;
                                }),
                        )
                      : null,
                ),
              )
            else
              _buscador(),
            const SizedBox(height: 12),
            Text('Tipo', style: tema.textTheme.titleSmall),
            const SizedBox(height: 6),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'incapacidad',
                  icon: Icon(Icons.local_hospital_outlined),
                  label: Text('Incapacidad'),
                ),
                ButtonSegment(
                  value: 'fallecimiento_familiar',
                  icon: Icon(Icons.sentiment_dissatisfied_outlined),
                  label: Text('Fallecimiento de familiar'),
                ),
              ],
              selected: {_tipo},
              onSelectionChanged: _enviando
                  ? null
                  : (s) => setState(() {
                      _tipo = s.first;
                      _errores = {};
                    }),
            ),
            const SizedBox(height: 12),
            if (_tipo == 'incapacidad')
              ..._incapacidad()
            else
              ..._fallecimiento(),
            const SizedBox(height: 12),
            Text('Fechas', style: tema.textTheme.titleSmall),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _enviando
                        ? null
                        : () => _elegirFecha(desde: true),
                    icon: const Icon(Icons.event),
                    label: Text('Desde ${fechaCorta(_desde)}'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _enviando
                        ? null
                        : () => _elegirFecha(desde: false),
                    icon: const Icon(Icons.event),
                    label: Text('Hasta ${fechaCorta(_hasta)}'),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${dias == 1 ? '1 día' : '$dias días'} · máximo '
                '${_tipo == 'incapacidad' ? '$maxDiasIncapacidadReporte' : '$maxDiasDueloReporte'} '
                'días; desde hasta $maxDiasAtrasReporte días atrás.',
                style: tema.textTheme.bodySmall,
              ),
            ),
            if (_errores['fechas'] != null) _error(_errores['fechas']!),
            const SizedBox(height: 16),
            Text(
              'Foto del documento (obligatoria)',
              style: tema.textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            if (_foto != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(_foto!, height: 220, fit: BoxFit.cover),
              ),
            OutlinedButton.icon(
              onPressed: _enviando ? null : _tomarFoto,
              icon: Icon(iconoBotonFoto),
              label: Text(textoBotonFoto(repetir: _foto != null)),
            ),
            if (_errores['foto'] != null) _error(_errores['foto']!),
            const SizedBox(height: 16),
            TextField(
              controller: _detalle,
              enabled: !_enviando,
              maxLines: 3,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Detalle (opcional)',
                border: OutlineInputBorder(),
              ),
            ),
            Card(
              color: tema.colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      color: tema.colorScheme.onPrimaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        avisoReportePendiente,
                        style: TextStyle(
                          color: tema.colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const ReglasBajaCard(),
            if (_errorEnvio != null) CajaError(_errorEnvio!),
            if (_progreso != null) ...[
              const LinearProgressIndicator(),
              Text(_progreso!),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton.icon(
            onPressed: _enviando ? null : _enviar,
            icon: _enviando
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send),
            label: const Text('Enviar reporte'),
          ),
        ),
      ),
    );
  }

  Widget _error(String texto) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(
      texto,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );

  List<Widget> _incapacidad() => [
    TextField(
      controller: _clinica,
      enabled: !_enviando,
      textCapitalization: TextCapitalization.words,
      decoration: InputDecoration(
        labelText: 'Nombre de la clínica',
        errorText: _errores['clinica'],
        border: const OutlineInputBorder(),
      ),
    ),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Es una clínica privada'),
      value: _privada,
      onChanged: _enviando
          ? null
          : (v) => setState(() {
              _privada = v;
              _errores.remove('privada');
            }),
    ),
    if (!_privada)
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          avisoClinicaPrivada,
          style: TextStyle(
            color: _errores['privada'] != null
                ? Theme.of(context).colorScheme.error
                : null,
          ),
        ),
      ),
    TextField(
      controller: _referencia,
      enabled: !_enviando,
      decoration: InputDecoration(
        labelText: 'Referencia médica',
        helperText: 'Número o código de la referencia de la clínica.',
        errorText: _errores['referencia'],
        border: const OutlineInputBorder(),
      ),
    ),
  ];

  List<Widget> _fallecimiento() => [
    DropdownButtonFormField<String>(
      initialValue: _parentesco,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Parentesco',
        errorText: _errores['parentesco'],
        border: const OutlineInputBorder(),
      ),
      items: [
        for (final e in parentescos.entries)
          DropdownMenuItem(value: e.key, child: Text(e.value)),
      ],
      onChanged: _enviando ? null : (v) => setState(() => _parentesco = v),
    ),
    const SizedBox(height: 12),
    TextField(
      controller: _fallecido,
      enabled: !_enviando,
      textCapitalization: TextCapitalization.words,
      decoration: InputDecoration(
        labelText: 'Nombre completo del fallecido',
        errorText: _errores['nombre'],
        border: const OutlineInputBorder(),
      ),
    ),
    const SizedBox(height: 12),
    TextField(
      controller: _dni,
      enabled: !_enviando,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(digitosIdentidad),
      ],
      decoration: InputDecoration(
        labelText: 'Número de identidad del fallecido',
        helperText: 'Solo números, sin guiones.',
        counterText: contadorIdentidad(_dni.text),
        errorText: _errores['dni'],
        border: const OutlineInputBorder(),
      ),
    ),
  ];

  Widget _buscador() {
    final texto = _busqueda.text.trim();
    final resultados = texto.isEmpty
        ? const <GuardiaResumen>[]
        : _guardias.where((g) => coincideGuardia(g, texto)).take(8).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _busqueda,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            labelText: 'Guardia: buscar por nombre o carnet',
            border: OutlineInputBorder(),
          ),
        ),
        if (_cargandoGuardias) const LinearProgressIndicator(),
        if (_errorGuardias != null)
          CajaError(_errorGuardias!, alReintentar: _cargarGuardias),
        if (texto.isNotEmpty && resultados.isEmpty && !_cargandoGuardias)
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text('Ningún guardia coincide.'),
          ),
        for (final g in resultados)
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(g.nombre),
            subtitle: Text(
              [
                if (g.codigoCarnet.isNotEmpty) g.codigoCarnet,
                g.puesto ?? 'Sin puesto vigente',
                if (!g.activo) 'De baja',
              ].join(' · '),
            ),
            onTap: () => setState(() {
              _guardiaId = g.id;
              _guardiaNombre = g.nombre;
              _busqueda.clear();
            }),
          ),
      ],
    );
  }
}
