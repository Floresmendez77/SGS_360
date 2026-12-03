// lib/features/guardias/guardias_tab.dart
// Pestaña "Guardias" (monitoreo, jefe_operaciones y rrhh): buscador por
// nombre o código de carnet, lista con foto, puesto actual y "De baja", y
// botón "Nuevo guardia". En pantalla grande, tabla con orden, búsqueda y
// filtro por estado (Paso 17).
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/responsivo.dart';
import '../../core/tabla.dart';
import '../monitoreo/comunes.dart';
import '../rrhh/rrhh_service.dart' show coincideNombre;
import '../expedientes/expediente_page.dart' show abrirExpediente;
import '../expedientes/expedientes_modelos.dart' show puedeEditarExpedientes;
import 'detalle_guardia_page.dart';
import 'guardias_service.dart';
import 'guardias_widgets.dart';
import 'nuevo_guardia_page.dart';

/// Filtro del buscador: nombre (sin tildes ni mayúsculas) o código de carnet.
bool coincideGuardia(GuardiaResumen g, String busqueda) {
  final b = busqueda.trim();
  if (b.isEmpty) return true;
  return coincideNombre(g.nombre, b) ||
      g.codigoCarnet.toLowerCase().contains(b.toLowerCase());
}

class GuardiasTab extends StatefulWidget {
  /// Rol de quien mira (se pasa al detalle del guardia).
  final String rol;

  const GuardiasTab({super.key, this.rol = ''});

  @override
  State<GuardiasTab> createState() => _GuardiasTabState();
}

class _GuardiasTabState extends State<GuardiasTab>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const GuardiasService();
  final _busqueda = TextEditingController();
  List<GuardiaResumen>? _lista;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    try {
      final l = await _servicio.listar();
      if (mounted) setState(() => _lista = l);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    }
  }

  Future<void> _nuevo() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const NuevoGuardiaPage()));
    if (mounted) await _cargar();
  }

  Future<void> _abrir(GuardiaResumen g) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DetalleGuardiaPage(guardiaId: g.id, rol: widget.rol),
      ),
    );
    if (mounted) await _cargar();
  }

  bool get _llenaExpedientes => puedeEditarExpedientes(widget.rol);

  Future<void> _expediente(GuardiaResumen g) =>
      abrirExpediente(context, guardiaId: g.id, nombre: g.nombre);

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final lista = _lista;
    final visibles = lista == null
        ? const <GuardiaResumen>[]
        : lista.where((g) => coincideGuardia(g, _busqueda.text)).toList();
    final boton = FloatingActionButton.extended(
      heroTag: 'nuevo_guardia',
      onPressed: _nuevo,
      icon: const Icon(Icons.person_add),
      label: const Text('Nuevo guardia'),
    );
    if (context.usaTablas) {
      return Scaffold(
        floatingActionButton: boton,
        body: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) CajaError(_error!, alReintentar: _cargar),
              if (lista == null && _error == null)
                const LinearProgressIndicator(),
              if (lista != null)
                Expanded(
                  child: TablaDatos<GuardiaResumen>(
                    filas: lista,
                    textoBuscar: 'Buscar por nombre o carnet',
                    ordenInicial: 1,
                    vacio: 'Todavía no hay guardias registrados.',
                    alTocar: _abrir,
                    acciones: [
                      IconButton(
                        tooltip: 'Actualizar',
                        onPressed: _cargar,
                        icon: const Icon(Icons.refresh),
                      ),
                    ],
                    columnas: [
                      ColumnaTabla(
                        titulo: 'Foto',
                        ancho: 64,
                        flex: 1,
                        exportable: false,
                        ordenable: false,
                        texto: (_) => '',
                        celda: (_, g) => FotoGuardia(
                          ruta: g.fotoRuta,
                          nombre: g.nombre,
                          tamano: 36,
                        ),
                      ),
                      ColumnaTabla(
                        titulo: 'Nombre',
                        ancho: 220,
                        flex: 4,
                        texto: (g) => g.nombre,
                      ),
                      ColumnaTabla(
                        titulo: 'Carnet',
                        texto: (g) => g.codigoCarnet,
                      ),
                      ColumnaTabla(
                        titulo: 'Puesto vigente',
                        ancho: 200,
                        flex: 4,
                        filtrable: true,
                        texto: (g) => g.puesto ?? 'Sin puesto vigente',
                      ),
                      ColumnaTabla(
                        titulo: 'Estado',
                        filtrable: true,
                        texto: (g) => g.activo ? 'Activo' : 'De baja',
                        celda: (_, g) =>
                            g.activo ? const Text('Activo') : const ChipBaja(),
                      ),
                      if (_llenaExpedientes)
                        ColumnaTabla(
                          titulo: 'Expediente',
                          ancho: 190,
                          flex: 3,
                          ordenable: false,
                          exportable: false,
                          texto: (_) => '',
                          celda: (_, g) => TextButton.icon(
                            onPressed: () => _expediente(g),
                            icon: const Icon(Icons.folder_shared_outlined),
                            label: const Text('Llenar expediente'),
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
    return Scaffold(
      floatingActionButton: boton,
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
          children: [
            TextField(
              controller: _busqueda,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Buscar por nombre o código de carnet',
                border: const OutlineInputBorder(),
                isDense: true,
                suffixIcon: _busqueda.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Limpiar',
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(_busqueda.clear),
                      ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            if (_error != null) CajaError(_error!, alReintentar: _cargar),
            if (lista == null && _error == null)
              const LinearProgressIndicator(),
            if (lista != null && visibles.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  lista.isEmpty
                      ? 'Todavía no hay guardias registrados.'
                      : 'Ningún guardia coincide con la búsqueda.',
                  textAlign: TextAlign.center,
                ),
              ),
            for (final g in visibles)
              Card(
                child: ListTile(
                  leading: FotoGuardia(ruta: g.fotoRuta, nombre: g.nombre),
                  title: Text(g.nombre),
                  subtitle: Text(
                    [
                      if (g.codigoCarnet.isNotEmpty) g.codigoCarnet,
                      g.puesto ?? 'Sin puesto vigente',
                    ].join(' · '),
                  ),
                  trailing: _llenaExpedientes
                      ? IconButton(
                          tooltip: 'Llenar expediente',
                          icon: const Icon(Icons.folder_shared_outlined),
                          onPressed: () => _expediente(g),
                        )
                      : g.activo
                      ? const Icon(Icons.chevron_right)
                      : const ChipBaja(),
                  onTap: () => _abrir(g),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
