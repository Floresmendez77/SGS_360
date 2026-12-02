// lib/features/admin/admin_page.dart
// "Administración" (monitoreo y jefe_operaciones): pestañas "Puestos"
// (agrupados por región, con "Mostrar inactivos" y "Nuevo puesto") y
// "Regiones" (con cantidad de puestos y "Nueva región").
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/tema.dart';
import '../monitoreo/comunes.dart';
import 'admin_service.dart';
import 'puesto_detalle_page.dart';
import 'puesto_form_page.dart';

class AdminPage extends StatelessWidget {
  const AdminPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Administración'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Puestos'),
              Tab(text: 'Regiones'),
            ],
          ),
        ),
        body: const TabBarView(children: [_PuestosTab(), _RegionesTab()]),
      ),
    );
  }
}

// ---------- Puestos ----------

class _PuestosTab extends StatefulWidget {
  const _PuestosTab();

  @override
  State<_PuestosTab> createState() => _PuestosTabState();
}

class _PuestosTabState extends State<_PuestosTab>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const AdminService();
  List<PuestoAdmin> _lista = [];
  bool _inactivos = false;
  bool _cargando = true;
  String? _error;

  @override
  bool get wantKeepAlive => true;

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
      final l = await _servicio.puestos();
      if (mounted) setState(() => _lista = l);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _nuevo() async {
    final ok = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => const PuestoFormPage()));
    if (ok != true || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Puesto creado.')));
    await _cargar();
  }

  Future<void> _abrir(PuestoAdmin p) async {
    final cambio = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PuestoDetallePage(puesto: p)),
    );
    if (cambio == true && mounted) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final grupos = agruparPorRegion(_lista, mostrarInactivos: _inactivos);
    final tema = Theme.of(context);
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'nuevo-puesto',
        onPressed: _nuevo,
        icon: const Icon(Icons.add_location_alt_outlined),
        label: const Text('Nuevo puesto'),
      ),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Mostrar inactivos'),
              value: _inactivos,
              onChanged: (v) => setState(() => _inactivos = v),
            ),
            if (_cargando) const LinearProgressIndicator(),
            if (_error != null) CajaError(_error!, alReintentar: _cargar),
            if (!_cargando && _error == null && grupos.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('No hay puestos.', textAlign: TextAlign.center),
              ),
            for (final g in grupos) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                child: Text(
                  '${g.region} (${g.puestos.length})',
                  style: tema.textTheme.titleMedium,
                ),
              ),
              for (final p in g.puestos) _tarjeta(context, p),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tarjeta(BuildContext context, PuestoAdmin p) {
    final tema = Theme.of(context);
    final est = context.estados;
    return Opacity(
      opacity: p.activo ? 1 : 0.6,
      child: Card(
        child: ListTile(
          onTap: () => _abrir(p),
          title: Row(
            children: [
              Expanded(child: Text(p.nombre)),
              if (!p.activo)
                Chip(
                  label: Text(
                    'Inactivo',
                    style: TextStyle(color: est.neutroTexto),
                  ),
                  backgroundColor: est.neutroFondo,
                  side: BorderSide.none,
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          subtitle: Text(
            'Radio ${p.radioMetros} m · Mínimo ${p.tiempoMinimoMinutos} min · '
            'Dotación ${p.dotacionRequerida}\n'
            'Guardias asignados ${p.guardiasAsignados} · '
            'Puntos de control ${p.puntosControl}',
            style: tema.textTheme.bodySmall,
          ),
          isThreeLine: true,
          trailing: const Icon(Icons.chevron_right),
        ),
      ),
    );
  }
}

// ---------- Regiones ----------

class _RegionesTab extends StatefulWidget {
  const _RegionesTab();

  @override
  State<_RegionesTab> createState() => _RegionesTabState();
}

class _RegionesTabState extends State<_RegionesTab>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const AdminService();
  List<RegionAdmin> _lista = [];
  bool _cargando = true;
  String? _error;

  @override
  bool get wantKeepAlive => true;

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
      final l = await _servicio.regiones();
      if (mounted) setState(() => _lista = l);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _nueva() async {
    final nombre = await showDialog<String>(
      context: context,
      builder: (_) => const _DialogoRegion(),
    );
    if (nombre == null || !mounted) return;
    try {
      await _servicio.crearRegion(nombre);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Región "$nombre" creada.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(mensajeDeError(e))));
      }
    }
    if (mounted) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final est = context.estados;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'nueva-region',
        onPressed: _nueva,
        icon: const Icon(Icons.add),
        label: const Text('Nueva región'),
      ),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
          children: [
            if (_cargando) const LinearProgressIndicator(),
            if (_error != null) CajaError(_error!, alReintentar: _cargar),
            if (!_cargando && _error == null && _lista.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('No hay regiones.', textAlign: TextAlign.center),
              ),
            for (final r in _lista)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.map_outlined),
                  title: Text(r.nombre),
                  subtitle: Text(
                    r.puestos == 1 ? '1 puesto' : '${r.puestos} puestos',
                  ),
                  trailing: r.activa
                      ? null
                      : Chip(
                          label: Text(
                            'Inactiva',
                            style: TextStyle(color: est.neutroTexto),
                          ),
                          backgroundColor: est.neutroFondo,
                          side: BorderSide.none,
                          visualDensity: VisualDensity.compact,
                        ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DialogoRegion extends StatefulWidget {
  const _DialogoRegion();

  @override
  State<_DialogoRegion> createState() => _DialogoRegionState();
}

class _DialogoRegionState extends State<_DialogoRegion> {
  final _nombre = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  void _aceptar() {
    final t = _nombre.text.trim();
    if (t.length < 3) {
      setState(() => _error = 'Escribe al menos 3 caracteres.');
      return;
    }
    Navigator.pop(context, t);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nueva región'),
      content: TextField(
        controller: _nombre,
        autofocus: true,
        maxLength: 80,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(labelText: 'Nombre', errorText: _error),
        onSubmitted: (_) => _aceptar(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _aceptar, child: const Text('Crear')),
      ],
    );
  }
}
