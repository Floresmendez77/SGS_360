// lib/features/reportes_ausencia/reporte_ausencia_detalle_page.dart
// Detalle de un reporte de incapacidad o fallecimiento: tipo, guardia y
// puesto, fechas, quién reportó, datos de la clínica o del fallecido (con
// "Copiar" el número de identidad para cotejar en el RNP) y la foto del
// documento (URL firmada de 'documentos' por 10 minutos, con zoom).
// RRHH: "Aprobar" y "Rechazar" con nota obligatoria. Si el guardia está de
// baja, ofrece "Reactivar". Cierra devolviendo true si algo cambió.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/responsivo.dart';
import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/tema.dart';
import '../bajas/reactivar_guardia.dart';
import '../monitoreo/comunes.dart';
import 'reportes_ausencia_service.dart';
import 'reportes_ausencia_widgets.dart';

class ReporteAusenciaDetallePage extends StatefulWidget {
  final ReporteAusencia reporte;
  final bool puedeVerificar;

  const ReporteAusenciaDetallePage({
    super.key,
    required this.reporte,
    this.puedeVerificar = false,
  });

  @override
  State<ReporteAusenciaDetallePage> createState() =>
      _ReporteAusenciaDetallePageState();
}

class _ReporteAusenciaDetallePageState
    extends State<ReporteAusenciaDetallePage> {
  final _servicio = const ReportesAusenciaService();
  late ReporteAusencia _r = widget.reporte;
  Future<String>? _url;
  bool _cambio = false;
  bool _enviando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _pedirUrl();
  }

  void _pedirUrl() {
    final ruta = _r.documentoRuta;
    if (ruta != null) setState(() => _url = _servicio.urlDocumento(ruta));
  }

  Future<void> _resolver({required bool aprobar}) async {
    final nota = await showDialog<String>(
      context: context,
      builder: (_) => _DialogoNota(aprobar: aprobar, reporte: _r),
    );
    if (nota == null || !mounted) return;
    setState(() {
      _enviando = true;
      _error = null;
    });
    try {
      final r = await _servicio.resolver(_r.id, aprobar: aprobar, nota: nota);
      _cambio = true;
      final res = resultadoResolucion(r);
      if (!mounted) return;
      setState(() {
        _r = ReporteAusencia(
          id: _r.id,
          guardiaId: _r.guardiaId,
          codigoCarnet: _r.codigoCarnet,
          nombre: _r.nombre,
          puestoNombre: _r.puestoNombre,
          tipo: _r.tipo,
          desde: _r.desde,
          hasta: _r.hasta,
          clinica: _r.clinica,
          clinicaPrivada: _r.clinicaPrivada,
          referenciaMedica: _r.referenciaMedica,
          parentesco: _r.parentesco,
          fallecidoNombre: _r.fallecidoNombre,
          fallecidoDni: _r.fallecidoDni,
          documentoRuta: _r.documentoRuta,
          detalle: _r.detalle,
          reportadoPorNombre: _r.reportadoPorNombre,
          creadoEn: _r.creadoEn,
          estado: res.aprobado ? 'verificado' : 'rechazado',
          notaResolucion: nota,
          resueltoEn: DateTime.now().toUtc(),
        );
      });
      if (res.guardiaDeBaja) {
        await _ofrecerReactivar(res.mensaje);
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(res.mensaje)));
      }
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _ofrecerReactivar(String mensaje) async {
    final reactivar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.person_off),
        title: const Text('El guardia está dado de baja'),
        content: Text(
          '$mensaje\n\n${_r.nombre} no aparece en el pase de lista. Si '
          'corresponde, puedes reactivarlo con un carnet nuevo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cerrar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reactivar'),
          ),
        ],
      ),
    );
    if (reactivar == true && mounted) {
      await reactivarGuardia(
        context,
        guardiaId: _r.guardiaId,
        nombre: _r.nombre,
      );
    }
  }

  void _copiar(String texto) {
    Clipboard.setData(ClipboardData(text: texto));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Número de identidad copiado.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final r = _r;
    Widget fila(String etiqueta, String valor, {Widget? accion}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 130,
            child: Text(etiqueta, style: tema.textTheme.bodySmall),
          ),
          Expanded(child: SelectableText(valor)),
          ?accion,
        ],
      ),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_cambio);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(nombreTipoReporte(r.tipo))),
        body: AnchoFormulario(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  ChipTipoReporte(r.tipo),
                  const Spacer(),
                  ChipEstadoReporte(r.estado),
                ],
              ),
              const SizedBox(height: 8),
              Text(r.nombre, style: tema.textTheme.titleLarge),
              Text(
                '${r.codigoCarnet.isEmpty ? '' : '${r.codigoCarnet} · '}'
                '${r.puestoNombre}',
              ),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      fila(
                        'Fechas',
                        '${r.rango} (${r.dias == 1 ? '1 día' : '${r.dias} días'})',
                      ),
                      fila(
                        'Reportó',
                        '${r.reportadoPorNombre}'
                            '${r.creadoEn == null ? '' : ' · ${momentoHonduras(r.creadoEn!)}'}',
                      ),
                      if (r.tipo == 'incapacidad') ...[
                        fila('Clínica', r.clinica ?? '—'),
                        fila(
                          'Privada',
                          r.clinicaPrivada == true
                              ? 'Sí'
                              : r.clinicaPrivada == false
                              ? 'No'
                              : '—',
                        ),
                        fila('Referencia médica', r.referenciaMedica ?? '—'),
                      ] else ...[
                        fila('Parentesco', nombreParentesco(r.parentesco)),
                        fila('Fallecido', r.fallecidoNombre ?? '—'),
                        fila(
                          'Identidad',
                          r.fallecidoDni ?? '—',
                          accion: r.fallecidoDni == null
                              ? null
                              : TextButton.icon(
                                  onPressed: () => _copiar(r.fallecidoDni!),
                                  icon: const Icon(Icons.copy, size: 18),
                                  label: const Text('Copiar'),
                                ),
                        ),
                      ],
                      if (r.detalle != null) fila('Detalle', r.detalle!),
                    ],
                  ),
                ),
              ),
              if (r.notaResolucion != null)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.fact_check_outlined),
                    title: const Text('Nota de RRHH'),
                    subtitle: Text(
                      '${r.notaResolucion}'
                      '${r.resueltoEn == null ? '' : '\n${momentoHonduras(r.resueltoEn!)}'}',
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Text('Foto del documento', style: tema.textTheme.titleSmall),
              const SizedBox(height: 6),
              _foto(context),
              if (_error != null) CajaError(_error!),
              if (widget.puedeVerificar && r.pendiente) ...[
                const SizedBox(height: 16),
                if (_enviando) const LinearProgressIndicator(),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: context.estados.alerta,
                        ),
                        onPressed: _enviando
                            ? null
                            : () => _resolver(aprobar: false),
                        icon: const Icon(Icons.close),
                        label: const Text('Rechazar'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _enviando
                            ? null
                            : () => _resolver(aprobar: true),
                        icon: const Icon(Icons.check),
                        label: const Text('Aprobar'),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              const ReglasBajaCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _foto(BuildContext context) {
    final url = _url;
    if (url == null) {
      return const Text('El reporte no tiene foto del documento.');
    }
    return FutureBuilder<String>(
      future: url,
      builder: (context, s) {
        if (s.hasError) {
          return CajaError(mensajeDeError(s.error!), alReintentar: _pedirUrl);
        }
        if (!s.hasData) return const LinearProgressIndicator();
        return InkWell(
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute(builder: (_) => _FotoCompleta(url: s.data!)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(
              children: [
                Image.network(
                  s.data!,
                  height: 260,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Padding(
                    padding: const EdgeInsets.all(16),
                    child: TextButton.icon(
                      onPressed: _pedirUrl,
                      icon: const Icon(Icons.refresh),
                      label: const Text(
                        'No se pudo cargar la foto (el enlace dura 10 '
                        'minutos). Toca para pedir otro.',
                      ),
                    ),
                  ),
                ),
                const Positioned(
                  right: 8,
                  bottom: 8,
                  child: CircleAvatar(child: Icon(Icons.zoom_in)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FotoCompleta extends StatelessWidget {
  final String url;

  const _FotoCompleta({required this.url});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Documento'),
      ),
      body: InteractiveViewer(
        maxScale: 6,
        child: Center(
          child: Image.network(
            url,
            errorBuilder: (_, _, _) => const Text(
              'No se pudo cargar la foto.',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

class _DialogoNota extends StatefulWidget {
  final bool aprobar;
  final ReporteAusencia reporte;

  const _DialogoNota({required this.aprobar, required this.reporte});

  @override
  State<_DialogoNota> createState() => _DialogoNotaState();
}

class _DialogoNotaState extends State<_DialogoNota> {
  final _nota = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _nota.dispose();
    super.dispose();
  }

  void _confirmar() {
    final e = validarNota(_nota.text);
    if (e != null) {
      setState(() => _error = e);
      return;
    }
    Navigator.pop(context, _nota.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.reporte;
    return AlertDialog(
      title: Text(widget.aprobar ? 'Aprobar reporte' : 'Rechazar reporte'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${nombreTipoReporte(r.tipo)} de ${r.nombre}, ${r.rango}.'),
            const SizedBox(height: 8),
            Text(
              widget.aprobar
                  ? 'Escribe qué verificaste (clínica confirmada, cotejado en '
                        'el RNP, etc.).'
                  : 'Escribe por qué se rechaza. Si el guardia ya suma 3 '
                        'faltas seguidas, la baja se aplica en este momento.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nota,
              autofocus: true,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Nota (mínimo $minNota caracteres)',
                errorText: _error,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _confirmar,
          child: Text(widget.aprobar ? 'Aprobar' : 'Rechazar'),
        ),
      ],
    );
  }
}
