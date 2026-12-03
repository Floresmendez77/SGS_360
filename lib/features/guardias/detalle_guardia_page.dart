// lib/features/guardias/detalle_guardia_page.dart
// Detalle del guardia (monitoreo, jefe_operaciones y rrhh): foto, nombre,
// código, puesto, turno, días libres y DNI (solo si guardias_privado devolvió
// fila). Acciones: carnet, editar datos, editar turno, cambiar de puesto y
// dar de baja. Supervisor y jefe_regional NO tienen acceso a esta pantalla.
// Llamados de atención: historial y "Nuevo llamado" solo para rrhh y
// jefe_operaciones (monitoreo no los ve).
// "Reportar incapacidad o fallecimiento" para monitoreo y jefe_operaciones;
// "Reactivar" (guardia de baja) para rrhh y jefe_operaciones.
// "Llenar expediente" para rrhh (Paso 17b).
import 'package:material_ui/material_ui.dart';

import '../../core/responsivo.dart';
import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../bajas/bajas_service.dart' show puedeReactivar;
import '../bajas/reactivar_guardia.dart';
import '../expedientes/expediente_page.dart' show abrirExpediente;
import '../expedientes/expedientes_modelos.dart' show puedeEditarExpedientes;
import '../llamados/llamados_service.dart';
import '../llamados/llamados_widgets.dart';
import '../monitoreo/comunes.dart';
import '../reportes_ausencia/reportar_ausencia_page.dart';
import '../reportes_ausencia/reportes_ausencia_service.dart'
    show puedeReportarAusencia;
import '../rrhh/dialogo_motivo.dart';
import 'carnet_page.dart';
import 'editar_guardia_pages.dart';
import 'guardias_logica.dart';
import 'guardias_service.dart';
import 'guardias_widgets.dart';

class DetalleGuardiaPage extends StatefulWidget {
  final String guardiaId;

  /// Rol de quien mira (decide si se muestran los llamados).
  final String rol;

  const DetalleGuardiaPage({super.key, required this.guardiaId, this.rol = ''});

  @override
  State<DetalleGuardiaPage> createState() => _DetalleGuardiaPageState();
}

class _DetalleGuardiaPageState extends State<DetalleGuardiaPage> {
  final _servicio = const GuardiasService();
  GuardiaDetalle? _d;
  String? _error;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    try {
      final d = await _servicio.detalle(widget.guardiaId);
      if (mounted) setState(() => _d = d);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    }
  }

  Future<void> _ir(Widget pagina, String aviso) async {
    final ok = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => pagina));
    if (ok != true || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(aviso)));
    await _cargar();
  }

  Future<void> _darDeBaja(GuardiaDetalle d) async {
    final motivo = await pedirMotivoYConfirmar(
      context,
      titulo: 'Dar de baja',
      resumen:
          '${d.guardia.nombre} quedará "De baja": ya no aparecerá en el pase '
          'de lista.',
      textoBoton: 'Dar de baja',
    );
    if (motivo == null || !mounted) return;
    setState(() => _ocupado = true);
    try {
      await _servicio.darDeBaja(guardiaId: d.guardia.id, motivo: motivo);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${d.guardia.nombre} quedó de baja.')),
      );
      await _cargar();
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    return Scaffold(
      appBar: AppBar(title: Text(d?.guardia.nombre ?? 'Guardia')),
      body: AnchoFormulario(
        child: RefreshIndicator(
          onRefresh: _cargar,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_error != null) CajaError(_error!, alReintentar: _cargar),
              if (d == null && _error == null) const LinearProgressIndicator(),
              if (d != null) ..._contenido(context, d),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _contenido(BuildContext context, GuardiaDetalle d) {
    final tema = Theme.of(context);
    final g = d.guardia;
    final t = d.turno;
    Widget fila(String etiqueta, String valor) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(etiqueta, style: tema.textTheme.bodySmall),
          ),
          Expanded(child: Text(valor)),
        ],
      ),
    );
    return [
      Center(
        child: FotoGuardia(
          ruta: g.fotoRuta,
          nombre: g.nombre,
          tamano: 140,
          redonda: false,
        ),
      ),
      const SizedBox(height: 12),
      Text(
        g.nombre,
        textAlign: TextAlign.center,
        style: tema.textTheme.titleLarge,
      ),
      if (!g.activo) const Center(child: ChipBaja()),
      const SizedBox(height: 8),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              fila('Código', g.codigoCarnet.isEmpty ? '—' : g.codigoCarnet),
              if (d.dni != null) fila('DNI', dniConGuiones(d.dni!)),
              fila('Puesto', t?.puesto ?? 'Sin puesto vigente'),
              if (t != null) ...[
                fila('Turno', t.horario),
                fila('Días libres', textoDiasLibres(t.diasLibres)),
                fila('Desde', fechaCorta(t.fechaInicio)),
              ],
              if (d.proximo != null)
                fila(
                  'Próximo',
                  '${d.proximo!.puesto} desde '
                      '${fechaCorta(d.proximo!.fechaInicio)} '
                      '(${d.proximo!.horario})',
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 8),
      if (_ocupado) const LinearProgressIndicator(),
      FilledButton.icon(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => CarnetPage(guardiaId: g.id)),
        ),
        icon: const Icon(Icons.badge),
        label: const Text('Ver carnet'),
      ),
      if (puedeEditarExpedientes(widget.rol)) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () =>
              abrirExpediente(context, guardiaId: g.id, nombre: g.nombre),
          icon: const Icon(Icons.folder_shared_outlined),
          label: const Text('Llenar expediente'),
        ),
      ],
      if (g.activo) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _ocupado
              ? null
              : () => _ir(EditarDatosPage(detalle: d), 'Datos guardados.'),
          icon: const Icon(Icons.edit),
          label: const Text('Editar datos'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _ocupado || t == null
              ? null
              : () => _ir(
                  EditarTurnoPage(nombre: g.nombre, turno: t),
                  'Turno guardado.',
                ),
          icon: const Icon(Icons.schedule),
          label: const Text('Editar turno'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _ocupado
              ? null
              : () => _ir(
                  CambiarPuestoPage(
                    guardiaId: g.id,
                    nombre: g.nombre,
                    actual: t,
                  ),
                  'Cambio de puesto registrado.',
                ),
          icon: const Icon(Icons.swap_horiz),
          label: const Text('Cambiar de puesto'),
        ),
        const SizedBox(height: 24),
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: tema.colorScheme.error),
          onPressed: _ocupado ? null : () => _darDeBaja(d),
          icon: const Icon(Icons.person_off),
          label: const Text('Dar de baja'),
        ),
      ],
      if (puedeReportarAusencia(widget.rol)) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _ocupado
              ? null
              : () => _ir(
                  ReportarAusenciaPage(
                    guardiaId: g.id,
                    guardiaNombre: g.nombre,
                  ),
                  'Reporte enviado. RRHH lo verificará.',
                ),
          icon: const Icon(Icons.medical_information_outlined),
          label: const Text('Reportar incapacidad o fallecimiento'),
        ),
      ],
      if (!g.activo && puedeReactivar(widget.rol)) ...[
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _ocupado
              ? null
              : () async {
                  final ok = await reactivarGuardia(
                    context,
                    guardiaId: g.id,
                    nombre: g.nombre,
                  );
                  if (ok && mounted) await _cargar();
                },
          icon: const Icon(Icons.restart_alt),
          label: const Text('Reactivar'),
        ),
      ],
      if (puedeVerLlamados(widget.rol)) ...[
        const SizedBox(height: 24),
        LlamadosGuardiaSeccion(
          guardiaId: g.id,
          guardiaNombre: g.nombre,
          puedeRegistrar: puedeRegistrarLlamado(widget.rol),
        ),
      ],
    ];
  }
}
