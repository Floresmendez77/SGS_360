// lib/features/dotacion/dotacion_widgets.dart
// Piezas compartidas: selector de fecha (hoy hasta 45 días atrás) y la
// lista de faltistas agrupada por situación.
import 'package:material_ui/material_ui.dart';

import '../../core/fecha_honduras.dart';
import '../../core/responsivo.dart';
import '../../core/tema.dart';
import 'dotacion_service.dart';

/// Botón con la fecha elegida; abre el calendario de hoy a 45 días atrás.
/// `hoy` debe venir de hoyHonduras(), nunca del reloj del teléfono.
class SelectorFechaDotacion extends StatelessWidget {
  final String fecha;
  final String hoy;
  final ValueChanged<String> alCambiar;
  final bool habilitado;

  const SelectorFechaDotacion({
    super.key,
    required this.fecha,
    required this.hoy,
    required this.alCambiar,
    this.habilitado = true,
  });

  Future<void> _elegir(BuildContext context) async {
    final h = DateTime.parse(hoy);
    final elegida = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(fecha),
      firstDate: h.subtract(const Duration(days: maxDiasDotacion)),
      lastDate: h,
      helpText: 'Fecha (máx. $maxDiasDotacion días atrás)',
    );
    if (elegida == null) return;
    final texto = textoDeFecha(elegida);
    if (validarFechaDotacion(texto, hoy) == null && texto != fecha) {
      alCambiar(texto);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: habilitado ? () => _elegir(context) : null,
      icon: const Icon(Icons.event),
      label: Text(
        fecha == hoy ? 'Hoy · ${fechaCorta(fecha)}' : fechaCorta(fecha),
      ),
    );
  }
}

/// Secciones "No asistió" y "Sin verificar", cada una con su contador.
/// Si `alRegistrarFalta` no es nulo, los "Sin verificar" muestran el botón
/// "Registrar falta".
class ListaFaltistas extends StatelessWidget {
  final List<Faltista> faltistas;
  final void Function(Faltista)? alRegistrarFalta;
  final bool mostrarPuesto;

  const ListaFaltistas({
    super.key,
    required this.faltistas,
    this.alRegistrarFalta,
    this.mostrarPuesto = true,
  });

  @override
  Widget build(BuildContext context) {
    final g = agruparFaltistas(faltistas);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _titulo(context, 'No asistió', g.noAsistio.length),
        if (g.noAsistio.isEmpty) _vacio('Nadie con falta confirmada.'),
        CuadriculaTarjetas(
          espacio: 8,
          children: [for (final f in g.noAsistio) _tarjeta(context, f)],
        ),
        _titulo(context, 'Sin verificar', g.sinVerificar.length),
        if (g.sinVerificar.isEmpty) _vacio('Nadie pendiente de revisar.'),
        CuadriculaTarjetas(
          espacio: 8,
          children: [for (final f in g.sinVerificar) _tarjeta(context, f)],
        ),
      ],
    );
  }

  Widget _titulo(BuildContext context, String texto, int n) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
    child: Row(
      children: [
        Expanded(
          child: Text(texto, style: Theme.of(context).textTheme.titleMedium),
        ),
        Badge(
          label: Text('$n'),
          isLabelVisible: true,
          backgroundColor: n == 0
              ? Theme.of(context).colorScheme.outline
              : null,
        ),
      ],
    ),
  );

  Widget _vacio(String texto) =>
      Padding(padding: const EdgeInsets.all(8), child: Text(texto));

  Widget _tarjeta(BuildContext context, Faltista f) {
    final tema = Theme.of(context);
    final est = context.estados;
    final (Color fondo, Color texto) = f.noAsistio
        ? (est.alertaFondo, est.alertaTexto)
        : (est.neutroFondo, est.neutroTexto);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    f.nombreCompleto,
                    style: tema.textTheme.titleMedium,
                  ),
                ),
                Chip(
                  label: Text(
                    f.noAsistio ? 'No asistió' : 'Sin verificar',
                    style: TextStyle(color: texto),
                  ),
                  backgroundColor: fondo,
                  side: BorderSide.none,
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            Text('Código: ${f.codigoCarnet.isEmpty ? '—' : f.codigoCarnet}'),
            if (mostrarPuesto) Text('Puesto: ${f.puestoNombre}'),
            Text('Turno: ${f.turno}'),
            if (f.noAsistio)
              Text(
                'Motivo: ${f.motivo ?? 'sin motivo registrado'}',
                style: tema.textTheme.bodyMedium?.copyWith(
                  fontStyle: f.motivo == null ? FontStyle.italic : null,
                ),
              ),
            if (f.sinVerificar && alRegistrarFalta != null)
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonalIcon(
                  onPressed: () => alRegistrarFalta!(f),
                  icon: const Icon(Icons.person_off),
                  label: const Text('Registrar falta'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
