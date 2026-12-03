// lib/features/rrhh/salarios_tab.dart
// Pestaña "Salarios": guardias activos con su salario diario vigente hoy.
// Los que no tienen salario van primero y en rojo. Tocar uno abre la hoja
// para fijar salario (con historial). En pantalla grande, tabla (Paso 17).
import 'package:material_ui/material_ui.dart';

import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import '../../core/responsivo.dart';
import '../../core/tabla.dart';
import '../monitoreo/comunes.dart';
import 'hoja_salario.dart';
import 'planilla_service.dart';
import 'rrhh_service.dart' show coincideNombre;

class SalariosTab extends StatefulWidget {
  const SalariosTab({super.key});

  @override
  State<SalariosTab> createState() => _SalariosTabState();
}

class _SalariosTabState extends State<SalariosTab>
    with AutomaticKeepAliveClientMixin {
  final _servicio = const PlanillaService();
  final _busqueda = TextEditingController();

  List<GuardiaSalario> _lista = [];
  List<String> _avisos = [];
  bool _cargando = true;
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
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final r = await _servicio.guardiasConSalario();
      if (!mounted) return;
      setState(() {
        _lista = r.datos;
        _avisos = r.avisos;
      });
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _abrir(GuardiaSalario g) async {
    final ok = await abrirHojaSalario(
      context,
      guardiaId: g.guardiaId,
      nombre: g.nombre,
    );
    if (ok != true || !mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Salario de ${g.nombre} guardado.')));
    await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final esquema = Theme.of(context).colorScheme;
    final visibles = _lista
        .where((g) => coincideNombre(g.nombre, _busqueda.text))
        .toList();
    final sinSalario = _lista.where((g) => g.vigente == null).length;
    final aviso = Card(
      color: esquema.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          '$sinSalario guardia(s) activo(s) sin salario fijado. La '
          'planilla no se puede cerrar hasta fijarlo.',
          style: TextStyle(color: esquema.onErrorContainer),
        ),
      ),
    );
    if (context.usaTablas) {
      return VistaTabla(
        arriba: [
          if (_cargando) const LinearProgressIndicator(),
          if (_error != null) CajaError(_error!, alReintentar: _cargar),
          AvisosDatos(_avisos),
          if (sinSalario > 0) aviso,
        ],
        tabla: TablaDatos<GuardiaSalario>(
          filas: _lista,
          textoBuscar: 'Buscar guardia',
          ordenInicial: 2,
          vacio: 'No hay guardias activos.',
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
              titulo: 'Guardia',
              ancho: 240,
              flex: 5,
              texto: (g) => g.nombre,
            ),
            ColumnaTabla(
              titulo: 'Vigente desde',
              texto: (g) =>
                  g.vigente == null ? '—' : fechaCorta(g.vigente!.vigenteDesde),
              valor: (g) => g.vigente?.vigenteDesde ?? '',
            ),
            ColumnaTabla(
              titulo: 'Estado',
              filtrable: true,
              // Los que no tienen salario quedan primero al ordenar.
              valor: (g) => g.vigente == null ? 0 : 1,
              texto: (g) => g.vigente == null ? 'Sin salario' : 'Con salario',
              celda: (_, g) => g.vigente == null
                  ? EtiquetaTabla(
                      'Sin salario',
                      fondo: esquema.errorContainer,
                      color: esquema.onErrorContainer,
                      icono: Icons.money_off,
                    )
                  : const Text('Con salario'),
            ),
            ColumnaTabla(
              titulo: 'Salario diario',
              numerica: true,
              texto: (g) => g.vigente == null
                  ? '—'
                  : formatoLempiras(g.vigente!.salarioDiario),
              valor: (g) => g.vigente?.salarioDiario ?? -1,
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          TextField(
            controller: _busqueda,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Buscar guardia por nombre',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          if (_cargando) const LinearProgressIndicator(),
          if (_error != null) CajaError(_error!, alReintentar: _cargar),
          AvisosDatos(_avisos),
          if (sinSalario > 0) aviso,
          for (final g in visibles) _tarjeta(context, g),
        ],
      ),
    );
  }

  Widget _tarjeta(BuildContext context, GuardiaSalario g) {
    final esquema = Theme.of(context).colorScheme;
    final s = g.vigente;
    final sin = s == null;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: sin
            ? BorderSide(color: esquema.error, width: 1.5)
            : BorderSide.none,
      ),
      child: ListTile(
        leading: Icon(
          sin ? Icons.money_off : Icons.payments_outlined,
          color: sin ? esquema.error : esquema.primary,
        ),
        title: Text(g.nombre),
        subtitle: Text(
          sin ? 'Sin salario fijado' : 'Desde ${fechaCorta(s.vigenteDesde)}',
          style: TextStyle(color: sin ? esquema.error : null),
        ),
        trailing: Text(
          sin ? '—' : formatoLempiras(s.salarioDiario),
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(color: sin ? esquema.error : null),
        ),
        onTap: () => _abrir(g),
      ),
    );
  }
}
