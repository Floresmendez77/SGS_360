// lib/features/supervisor/pasar_lista.dart
// Pase de lista dentro de "Visita en curso".
// - Presente / Tardó: carnet (QR, o "No trae carnet") -> foto en vivo ->
//   (minutos, si tardó) -> subir foto -> registrar_asistencia.
// - Ausente: motivo -> registrar_asistencia.
// "En turno" y "Día libre" son SOLO para mostrar: el servidor valida todo y
// sus errores se muestran tal cual, sin cambiar la lista.
// Arriba, el resumen "Presentes X de Y" (Y = dotación requerida del puesto).
// Presentes y tardes muestran su cupo ("Cupo 001", lo asigna el servidor);
// después de marcarlos se abre un aviso corto con foto, cupo y llegada.
// Al abrir se leen las ausencias justificadas del puesto
// (ausencias_del_puesto): esos guardias llevan el chip "Incapacidad hasta
// DD/MM" y solo la opción de escanear el carnet si sí llegaron. Si no se
// pueden leer, la lista funciona como antes.
// Menú del guardia: "Reportar incapacidad o fallecimiento". El diálogo de
// "Ausente" avisa que la tercera falta seguida sin justificar da de baja.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/tema.dart';
import '../ausencias/ausencias_service.dart';
import '../ausencias/ausencias_widgets.dart';
import '../guardias/guardias_widgets.dart' show FotoGuardia;
import '../reportes_ausencia/reportar_ausencia_page.dart';
import '../reportes_ausencia/reportes_ausencia_service.dart'
    show avisoTerceraFalta;
import 'escanear_carnet_page.dart';
import 'foto_en_vivo.dart';
import 'lista_service.dart';

class PasarLista extends StatefulWidget {
  final String visitaId;
  final String puestoId;
  final String puestoNombre;

  const PasarLista({
    super.key,
    required this.visitaId,
    required this.puestoId,
    required this.puestoNombre,
  });

  @override
  State<PasarLista> createState() => PasarListaState();
}

class PasarListaState extends State<PasarLista> {
  final _servicio = const ListaService();

  List<GuardiaEnLista> _lista = [];
  int _dotacion = 0; // 0 = no se muestra "de Y"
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

  /// Ausencias justificadas de hoy por guardia_id (vacío si no se pudo leer).
  Map<String, AusenciaPuesto> _ausencias = const {};

  @override
  void initState() {
    super.initState();
    recargar();
    _cargarAusencias();
  }

  Future<void> _cargarAusencias() async {
    try {
      final a = await const AusenciasService().delPuesto(widget.puestoId);
      if (mounted) setState(() => _ausencias = a);
    } catch (_) {
      // Sin ausencias: la pantalla sigue funcionando como antes.
    }
  }

  AusenciaPuesto? _justificado(GuardiaEnLista g) =>
      g.guardiaId.isEmpty ? null : _ausencias[g.guardiaId];

  /// Guardias en turno que faltan por marcar (solo para avisar). Los
  /// justificados no hace falta marcarlos.
  int get sinMarcar => contarSinMarcar([
    for (final g in _lista)
      if (_justificado(g) == null) g,
  ]);

  /// Vuelve a leer la lista. Si falla, la lista anterior se queda igual.
  Future<void> recargar() async {
    setState(() {
      _cargando = true;
      _errorCarga = null;
    });
    try {
      final r = await Future.wait([
        _servicio.cargarLista(
          visitaId: widget.visitaId,
          puestoId: widget.puestoId,
        ),
        _servicio.dotacionRequerida(widget.puestoId),
      ]);
      if (mounted) {
        setState(() {
          _lista = r[0] as List<GuardiaEnLista>;
          _dotacion = r[1] as int;
        });
      }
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
        if (!mounted) return;
        final marcado = _lista
            .where((x) => x.asignacionId == g.asignacionId)
            .firstOrNull;
        if (marcado != null && marcado.cupo != null) {
          await _mostrarCupo(marcado);
        }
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
      final foto = await tomarFotoEnVivo();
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

  Future<void> _reportar(GuardiaEnLista g) async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ReportarAusenciaPage(
          guardiaId: g.guardiaId,
          guardiaNombre: g.nombre,
        ),
      ),
    );
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reporte enviado. RRHH lo verificará.')),
      );
    }
  }

  /// Aviso corto después de marcar presente o tardó.
  Future<void> _mostrarCupo(GuardiaEnLista g) {
    return showDialog<void>(
      context: context,
      builder: (ctx) {
        final tema = Theme.of(ctx);
        final est = ctx.estados;
        final tarde = g.estado == EstadoAsistencia.tardo;
        return AlertDialog(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FotoGuardia(ruta: g.fotoRuta, nombre: g.nombre, tamano: 120),
              const SizedBox(height: 12),
              Text(
                textoCupo(g.cupo!),
                style: tema.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                g.nombre,
                textAlign: TextAlign.center,
                style: tema.textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text('Llegada: ${g.horaLlegada ?? '—'}'),
              const SizedBox(height: 4),
              Text(
                textoPuntualidad(g.estado, g.minutosTarde),
                style: TextStyle(
                  color: tarde ? est.tardeTexto : est.okTexto,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Siguiente'),
            ),
          ],
        );
      },
    );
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
        descripcion:
            'Motivo de la ausencia de ${g.nombre}.\n\n$avisoTerceraFalta',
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
        _resumen(context),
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
    final justificado = _justificado(g);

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
                        if (!pendiente && g.sinCarnet) const Text('Sin carnet'),
                        if (justificado != null) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: ChipTipoAusencia(
                              tipo: justificado.tipo,
                              texto: justificado.texto,
                            ),
                          ),
                          if (pendiente)
                            Text(
                              textoNoHaceFaltaMarcar,
                              style: tema.textTheme.bodySmall,
                            ),
                        ],
                        if (g.cupo != null &&
                            g.estado != EstadoAsistencia.ausente)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Chip(
                              avatar: const Icon(
                                Icons.confirmation_number_outlined,
                                size: 16,
                              ),
                              label: Text(textoCupo(g.cupo!)),
                              visualDensity: VisualDensity.compact,
                              side: BorderSide.none,
                              backgroundColor: esquema.primaryContainer,
                              labelStyle: TextStyle(
                                color: esquema.onPrimaryContainer,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  _chipEstado(context, g),
                  if (g.guardiaId.isNotEmpty)
                    PopupMenuButton<String>(
                      tooltip: 'Más opciones',
                      enabled: !bloqueado,
                      onSelected: (_) => _reportar(g),
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'reportar',
                          child: ListTile(
                            leading: Icon(Icons.medical_information_outlined),
                            title: Text('Reportar incapacidad o fallecimiento'),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              if (pendiente && activo && justificado != null) ...[
                const SizedBox(height: 10),
                // Justificado: solo si sí llegó, escaneando su carnet.
                OutlinedButton.icon(
                  onPressed: bloqueado
                      ? null
                      : () => _marcarPresente(g, tarde: false),
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Sí llegó: escanear carnet'),
                ),
              ] else if (pendiente && activo) ...[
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

  /// Nombre del puesto y "Presentes X de Y".
  Widget _resumen(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final presentes = contarPresentes(_lista);
    final incompleto = _dotacion > 0 && presentes < _dotacion;
    return Card(
      color: esquema.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            const Icon(Icons.groups_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.puestoNombre, style: tema.textTheme.titleMedium),
                  Text(
                    textoPresentes(presentes, _dotacion),
                    style: tema.textTheme.titleSmall?.copyWith(
                      color: incompleto ? context.estados.alertaTexto : null,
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
    final est = context.estados;
    final (Color fondo, Color texto) = switch (g.estado) {
      EstadoAsistencia.pendiente => (est.neutroFondo, est.neutroTexto),
      EstadoAsistencia.presente => (est.okFondo, est.okTexto),
      EstadoAsistencia.tardo => (est.tardeFondo, est.tardeTexto),
      EstadoAsistencia.ausente => (est.alertaFondo, est.alertaTexto),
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
