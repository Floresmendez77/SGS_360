// lib/features/guardias/guardias_widgets.dart
// Piezas compartidas de las pantallas de guardias: foto con URL firmada,
// chip "De baja", selector de turno (horas + días libres) y fecha.
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/fecha_honduras.dart';
import '../supervisor/lista_service.dart' show inicialesDe;
import 'guardias_logica.dart';
import 'guardias_service.dart';

/// Foto del guardia desde `foto_ruta` (tal cual viene de la base). Si no hay
/// foto o no carga, muestra las iniciales.
class FotoGuardia extends StatefulWidget {
  final String ruta;
  final String nombre;
  final double tamano;
  final bool redonda;

  const FotoGuardia({
    super.key,
    required this.ruta,
    required this.nombre,
    this.tamano = 48,
    this.redonda = true,
  });

  @override
  State<FotoGuardia> createState() => _FotoGuardiaState();
}

class _FotoGuardiaState extends State<FotoGuardia> {
  Future<String>? _url;

  @override
  void initState() {
    super.initState();
    _pedir();
  }

  @override
  void didUpdateWidget(FotoGuardia old) {
    super.didUpdateWidget(old);
    if (old.ruta != widget.ruta) _pedir();
  }

  void _pedir() {
    _url = hayFoto(widget.ruta)
        ? const GuardiasService().urlFoto(widget.ruta)
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final iniciales = Container(
      color: esquema.primaryContainer,
      alignment: Alignment.center,
      child: Text(
        inicialesDe(widget.nombre),
        style: TextStyle(
          color: esquema.onPrimaryContainer,
          fontWeight: FontWeight.bold,
          fontSize: widget.tamano / 2.8,
        ),
      ),
    );
    final contenido = _url == null
        ? iniciales
        : FutureBuilder<String>(
            future: _url,
            builder: (context, snap) {
              if (snap.hasError) return iniciales;
              if (!snap.hasData) {
                return ColoredBox(color: esquema.surfaceContainerHighest);
              }
              return Image.network(
                snap.data!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => iniciales,
              );
            },
          );
    final radio = widget.redonda
        ? BorderRadius.circular(widget.tamano)
        : BorderRadius.circular(8);
    return ClipRRect(
      borderRadius: radio,
      child: SizedBox(
        width: widget.tamano,
        height: widget.tamano,
        child: contenido,
      ),
    );
  }
}

/// Vista previa de una foto recién tomada (bytes en memoria).
class FotoTomada extends StatelessWidget {
  final Uint8List bytes;
  final double tamano;

  const FotoTomada(this.bytes, {super.key, this.tamano = 96});

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: Image.memory(
      bytes,
      width: tamano,
      height: tamano,
      fit: BoxFit.cover,
    ),
  );
}

class ChipBaja extends StatelessWidget {
  const ChipBaja({super.key});

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Chip(
      label: const Text('De baja'),
      visualDensity: VisualDensity.compact,
      backgroundColor: esquema.errorContainer,
      labelStyle: TextStyle(color: esquema.onErrorContainer),
      side: BorderSide.none,
    );
  }
}

/// Horas de entrada/salida ("HH:MM:SS") y días libres (1 = lunes ... 7).
/// Controlado desde afuera.
class SelectorTurno extends StatelessWidget {
  final String? entrada;
  final String? salida;
  final Set<int> diasLibres;
  final ValueChanged<String> alCambiarEntrada;
  final ValueChanged<String> alCambiarSalida;
  final ValueChanged<Set<int>> alCambiarDias;
  final String? errorHoras;
  final String? errorDias;

  const SelectorTurno({
    super.key,
    required this.entrada,
    required this.salida,
    required this.diasLibres,
    required this.alCambiarEntrada,
    required this.alCambiarSalida,
    required this.alCambiarDias,
    this.errorHoras,
    this.errorDias,
  });

  Future<void> _elegir(
    BuildContext context,
    String? actual,
    String porDefecto,
    String ayuda,
    ValueChanged<String> alElegir,
  ) async {
    final p = partesHora(actual ?? porDefecto);
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: p.hora, minute: p.minuto),
      helpText: ayuda,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (t != null) alElegir(horaBase(t.hour, t.minute));
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    Widget boton(
      String etiqueta,
      String? valor,
      String porDefecto,
      ValueChanged<String> alElegir,
    ) => Expanded(
      child: OutlinedButton.icon(
        onPressed: () =>
            _elegir(context, valor, porDefecto, etiqueta, alElegir),
        icon: const Icon(Icons.schedule),
        label: Text(
          valor == null ? etiqueta : '$etiqueta: ${horaCorta(valor)}',
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            boton('Entrada', entrada, '06:00:00', alCambiarEntrada),
            const SizedBox(width: 8),
            boton('Salida', salida, '18:00:00', alCambiarSalida),
          ],
        ),
        if (errorHoras != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              errorHoras!,
              style: TextStyle(color: tema.colorScheme.error),
            ),
          ),
        const SizedBox(height: 12),
        Text('Días libres', style: tema.textTheme.labelLarge),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          children: [
            for (var d = 1; d <= 7; d++)
              FilterChip(
                label: Text(letrasDias[d - 1]),
                tooltip: nombresDias[d - 1],
                selected: diasLibres.contains(d),
                showCheckmark: false,
                onSelected: (sel) => alCambiarDias(
                  sel ? ({...diasLibres, d}) : ({...diasLibres}..remove(d)),
                ),
              ),
          ],
        ),
        Text(
          'Libres: ${textoDiasLibres(diasLibres)}',
          style: tema.textTheme.bodySmall,
        ),
        if (errorDias != null)
          Text(errorDias!, style: TextStyle(color: tema.colorScheme.error)),
      ],
    );
  }
}

/// Botón de fecha (yyyy-MM-dd) limitado a 7 días atrás y 60 adelante de hoy
/// en Honduras.
class SelectorFechaInicio extends StatelessWidget {
  final String etiqueta;
  final String fecha;
  final String hoy;
  final ValueChanged<String> alCambiar;
  final String? error;

  const SelectorFechaInicio({
    super.key,
    required this.etiqueta,
    required this.fecha,
    required this.hoy,
    required this.alCambiar,
    this.error,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          onPressed: () async {
            final elegida = await showDatePicker(
              context: context,
              initialDate: DateTime.parse(fecha),
              firstDate: DateTime.parse(sumarDias(hoy, -diasAtrasInicio)),
              lastDate: DateTime.parse(sumarDias(hoy, diasAdelanteInicio)),
              helpText: etiqueta,
            );
            if (elegida != null) alCambiar(textoDeFecha(elegida));
          },
          icon: const Icon(Icons.event),
          label: Text('$etiqueta: ${fechaCorta(fecha)}'),
        ),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    );
  }
}
