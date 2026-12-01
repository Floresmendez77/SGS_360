// lib/features/supervisor/pasar_lista.dart
// Pase de lista dentro de "Visita en curso".
// - Presente / Tardó: carnet (QR, o "No trae carnet") -> foto en vivo ->
//   (minutos, si tardó) -> subir foto -> registrar_asistencia.
// - Ausente: motivo -> registrar_asistencia.
// "En turno" y "Día libre" son SOLO para mostrar: el servidor valida todo y
// sus errores se muestran tal cual, sin cambiar la lista.
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import 'escanear_carnet_page.dart';
import 'lista_service.dart';

const _maxBytesFoto = 3 * 1024 * 1024;

class PasarLista extends StatefulWidget {
  final String visitaId;
  final String puestoId;

  const PasarLista({super.key, required this.visitaId, required this.puestoId});

  @override
  State<PasarLista> createState() => PasarListaState();
}

class PasarListaState extends State<PasarLista> {
  final _servicio = const ListaService();

  List<GuardiaEnLista> _lista = [];
  bool _cargando = true;
  String? _errorCarga;

  /// Asignación que se está marcando (bloquea todos los botones).
  String? _ocupadoEn;
  String? _progreso; // texto mientras sube la foto o llama al servidor

  /// Último error de marca y a qué asignación corresponde.
  String? _errorMarca;
  String? _errorMarcaDe;

  /// Asignaciones con "No trae carnet" activado.
  final _sinCarnet = <String>{};

  /// URL firmada por ruta de foto (se pide una sola vez).
  final _urls = <String, Future<String>>{};

  @override
  void initState() {
    super.initState();
    recargar();
  }

  /// Vuelve a leer la lista. Si falla, la lista anterior se queda igual.
  Future<void> recargar() async {
    setState(() {
      _cargando = true;
      _errorCarga = null;
    });
    try {
      final lista = await _servicio.cargarLista(
        visitaId: widget.visitaId,
        puestoId: widget.puestoId,
      );
      if (mounted) setState(() => _lista = lista);
    } catch (e) {
      if (mounted) setState(() => _errorCarga = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  // ---------- Marcas ----------

  /// Ejecuta un flujo de marca con los botones bloqueados. Si sale bien,
  /// recarga la lista; si falla, solo muestra el error.
  Future<void> _conBloqueo(
    GuardiaEnLista g,
    Future<bool> Function() flujo,
  ) async {
    if (_ocupadoEn != null) return;
    setState(() {
      _ocupadoEn = g.asignacionId;
      _errorMarca = null;
      _errorMarcaDe = null;
    });
    try {
      final hecho = await flujo();
      if (!mounted) return;
      if (hecho) {
        _sinCarnet.remove(g.asignacionId);
        setState(() => _progreso = 'Actualizando lista…');
        await recargar();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMarca = mensajeDeError(e);
          _errorMarcaDe = g.asignacionId;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _ocupadoEn = null;
          _progreso = null;
        });
      }
    }
  }

  void _marcarPresente(GuardiaEnLista g, {required bool tarde}) {
    _conBloqueo(g, () async {
      // 1) Carnet (se manda tal cual; null si no trae)
      String? carnet;
      if (!_sinCarnet.contains(g.asignacionId)) {
        carnet = await Navigator.of(context).push<String>(
          MaterialPageRoute(
            builder: (_) => EscanearCarnetPage(nombreGuardia: g.nombre),
          ),
        );
        if (carnet == null || !mounted) return false;
      }

      // 2) Foto en vivo
      final foto = await _tomarFoto();
      if (foto == null || !mounted) return false;

      // 3) Minutos de tardanza
      var minutos = 0;
      if (tarde) {
        final m = await _pedirMinutos(g);
        if (m == null || !mounted) return false;
        minutos = m;
      }

      // 4) Subir la foto justo antes de llamar al servidor
      setState(() => _progreso = 'Subiendo foto…');
      final ruta = await _servicio.subirEvidencia(
        visitaId: widget.visitaId,
        asignacionId: g.asignacionId,
        bytes: foto,
      );
      if (!mounted) return false;
      setState(() => _progreso = 'Registrando…');
      await _servicio.registrarAsistencia(
        visitaId: widget.visitaId,
        asignacionId: g.asignacionId,
        presente: true,
        codigoCarnet: carnet,
        fotoRuta: ruta,
        minutosTarde: minutos,
      );
      return true;
    });
  }

  void _marcarAusente(GuardiaEnLista g) {
    _conBloqueo(g, () async {
      final motivo = await _pedirMotivo(g);
      if (motivo == null || !mounted) return false;
      setState(() => _progreso = 'Registrando…');
      await _servicio.registrarAsistencia(
        visitaId: widget.visitaId,
        asignacionId: g.asignacionId,
        presente: false,
        motivo: motivo,
      );
      return true;
    });
  }

  /// Foto SOLO con la cámara, comprimida. Devuelve null si se cancela.
  Future<Uint8List?> _tomarFoto() async {
    final XFile? archivo;
    try {
      archivo = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: 1280,
        imageQuality: 70,
      );
    } on PlatformException {
      throw const AvisoUsuario(
        'No se pudo abrir la cámara. Revisa el permiso de cámara en Ajustes '
        'del celular.',
      );
    }
    if (archivo == null) return null;
    final bytes = await archivo.readAsBytes();
    if (bytes.length >= _maxBytesFoto) {
      throw const AvisoUsuario(
        'La foto pesa demasiado (más de 3 MB). Tómala de nuevo.',
      );
    }
    return bytes;
  }

  Future<int?> _pedirMinutos(GuardiaEnLista g) async {
    final texto = await showDialog<String>(
      context: context,
      builder: (_) => _DialogoTexto(
        titulo: 'Minutos de tardanza',
        descripcion: '¿Cuántos minutos tardó ${g.nombre}?',
        etiqueta: 'Minutos (1 a 720)',
        numerico: true,
        validar: (t) {
          final n = int.tryParse(t.trim());
          if (n == null || n < 1 || n > 720) {
            return 'Escribe un número entero de 1 a 720.';
          }
          return null;
        },
      ),
    );
    return texto == null ? null : int.parse(texto.trim());
  }

  Future<String?> _pedirMotivo(GuardiaEnLista g) async {
    final texto = await showDialog<String>(
      context: context,
      builder: (_) => _DialogoTexto(
        titulo: 'Ausente',
        descripcion: 'Motivo de la ausencia de ${g.nombre}.',
        etiqueta: 'Motivo',
        numerico: false,
        validar: (t) =>
            t.trim().length < 5 ? 'Escribe al menos 5 letras.' : null,
      ),
    );
    return texto?.trim();
  }

  // ---------- Interfaz ----------

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Pasar lista', style: tema.textTheme.titleLarge),
            ),
            if (_cargando)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (_errorCarga != null) ...[
          _cajaError(context, _errorCarga!),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _cargando ? null : recargar,
            child: const Text('Reintentar'),
          ),
        ],
        if (!_cargando && _errorCarga == null && _lista.isEmpty)
          const Text('No hay guardias asignados a este puesto hoy.'),
        for (final g in _lista) _tarjeta(context, g),
      ],
    );
  }

  Widget _tarjeta(BuildContext context, GuardiaEnLista g) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final diaLibre = g.diaLibreHoy();
    final enTurno = g.enTurno();
    final activo = !diaLibre && enTurno;
    final pendiente = g.estado == EstadoAsistencia.pendiente;
    final ocupadoAqui = _ocupadoEn == g.asignacionId;
    final bloqueado = _ocupadoEn != null || _cargando;
    final sinCarnet = _sinCarnet.contains(g.asignacionId);

    final String aviso;
    final Color colorAviso;
    if (diaLibre) {
      aviso = 'Día libre';
      colorAviso = esquema.onSurfaceVariant;
    } else if (enTurno) {
      aviso = 'En turno ahora';
      colorAviso = esquema.primary;
    } else {
      aviso = 'Fuera de turno';
      colorAviso = esquema.onSurfaceVariant;
    }

    return Opacity(
      opacity: activo || !pendiente ? 1 : 0.5,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _avatar(g),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(g.nombre, style: tema.textTheme.titleMedium),
                        Text('Turno ${g.turno}'),
                        Text(
                          aviso,
                          style: TextStyle(
                            color: colorAviso,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (!pendiente && g.sinCarnet)
                          const Text('Sin carnet'),
                      ],
                    ),
                  ),
                  _chipEstado(context, g),
                ],
              ),
              if (pendiente && activo) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton(
                      onPressed: bloqueado
                          ? null
                          : () => _marcarPresente(g, tarde: false),
                      child: const Text('Presente'),
                    ),
                    OutlinedButton(
                      onPressed: bloqueado
                          ? null
                          : () => _marcarPresente(g, tarde: true),
                      child: const Text('Tardó'),
                    ),
                    OutlinedButton(
                      onPressed: bloqueado ? null : () => _marcarAusente(g),
                      child: const Text('Ausente'),
                    ),
                    FilterChip(
                      label: const Text('No trae carnet'),
                      selected: sinCarnet,
                      onSelected: bloqueado
                          ? null
                          : (v) => setState(() {
                              if (v) {
                                _sinCarnet.add(g.asignacionId);
                              } else {
                                _sinCarnet.remove(g.asignacionId);
                              }
                            }),
                    ),
                  ],
                ),
              ],
              if (ocupadoAqui && _progreso != null) ...[
                const SizedBox(height: 10),
                const LinearProgressIndicator(),
                const SizedBox(height: 4),
                Text(_progreso!),
              ],
              if (_errorMarca != null && _errorMarcaDe == g.asignacionId) ...[
                const SizedBox(height: 10),
                _cajaError(context, _errorMarca!),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _avatar(GuardiaEnLista g) {
    final iniciales = Text(inicialesDe(g.nombre));
    if (!g.tieneFoto) return CircleAvatar(radius: 24, child: iniciales);
    final url = _urls.putIfAbsent(
      g.fotoRuta,
      () => _servicio.urlFotoGuardia(g.fotoRuta),
    );
    return FutureBuilder<String>(
      future: url,
      builder: (context, snap) => CircleAvatar(
        radius: 24,
        foregroundImage: snap.hasData ? NetworkImage(snap.data!) : null,
        onForegroundImageError: snap.hasData ? (_, _) {} : null,
        child: iniciales,
      ),
    );
  }

  Widget _chipEstado(BuildContext context, GuardiaEnLista g) {
    final esquema = Theme.of(context).colorScheme;
    final (Color fondo, Color texto) = switch (g.estado) {
      EstadoAsistencia.pendiente => (
        esquema.surfaceContainerHighest,
        esquema.onSurfaceVariant,
      ),
      EstadoAsistencia.presente => (
        esquema.primaryContainer,
        esquema.onPrimaryContainer,
      ),
      EstadoAsistencia.tardo => (
        esquema.tertiaryContainer,
        esquema.onTertiaryContainer,
      ),
      EstadoAsistencia.ausente => (
        esquema.errorContainer,
        esquema.onErrorContainer,
      ),
    };
    return Chip(
      label: Text(g.textoEstado, style: TextStyle(color: texto)),
      backgroundColor: fondo,
      side: BorderSide.none,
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

/// Diálogo con un campo de texto. Devuelve el texto si es válido, o null.
class _DialogoTexto extends StatefulWidget {
  final String titulo;
  final String descripcion;
  final String etiqueta;
  final bool numerico;
  final String? Function(String) validar;

  const _DialogoTexto({
    required this.titulo,
    required this.descripcion,
    required this.etiqueta,
    required this.numerico,
    required this.validar,
  });

  @override
  State<_DialogoTexto> createState() => _DialogoTextoState();
}

class _DialogoTextoState extends State<_DialogoTexto> {
  final _control = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _control.dispose();
    super.dispose();
  }

  void _aceptar() {
    final error = widget.validar(_control.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(_control.text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.titulo),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.descripcion),
          const SizedBox(height: 12),
          TextField(
            controller: _control,
            autofocus: true,
            keyboardType: widget.numerico
                ? TextInputType.number
                : TextInputType.text,
            inputFormatters: widget.numerico
                ? [FilteringTextInputFormatter.digitsOnly]
                : null,
            maxLines: widget.numerico ? 1 : 3,
            minLines: 1,
            decoration: InputDecoration(
              labelText: widget.etiqueta,
              errorText: _error,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: widget.numerico ? (_) => _aceptar() : null,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _aceptar, child: const Text('Aceptar')),
      ],
    );
  }
}
