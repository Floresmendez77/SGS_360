// lib/features/rrhh/impacto_pago.dart
// Bloque "Impacto en el pago": cuánto vale el día que se descontaría según
// el salario vigente en la fecha de la asistencia, y aviso si ese día ya se
// descuenta por otra causa (no se descuenta dos veces). Solo informativo:
// el servidor calcula la planilla.
import 'package:material_ui/material_ui.dart';

import '../../core/tema.dart';
import '../../core/errores.dart';
import '../../core/fecha_honduras.dart';
import 'hoja_salario.dart';
import 'planilla_service.dart';
import 'rrhh_service.dart';

class ImpactoPagoCard extends StatefulWidget {
  final AsistenciaRrhh asistencia;
  final CausaDescuento causa;

  const ImpactoPagoCard({
    super.key,
    required this.asistencia,
    required this.causa,
  });

  @override
  State<ImpactoPagoCard> createState() => _ImpactoPagoCardState();
}

class _ImpactoPagoCardState extends State<ImpactoPagoCard> {
  final _servicio = const PlanillaService();
  ImpactoPago? _impacto;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _error = null;
      _impacto = null;
    });
    try {
      final i = await _servicio.impacto(
        asistencia: widget.asistencia,
        causa: widget.causa,
      );
      if (mounted) setState(() => _impacto = i);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    }
  }

  Future<void> _fijarSalario() async {
    final ok = await abrirHojaSalario(
      context,
      guardiaId: widget.asistencia.guardiaId,
      nombre: widget.asistencia.guardia,
    );
    if (ok == true && mounted) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final i = _impacto;
    final List<Widget> cuerpo;
    if (_error != null) {
      cuerpo = [
        Text(_error!, style: TextStyle(color: esquema.error)),
        TextButton(onPressed: _cargar, child: const Text('Reintentar')),
      ];
    } else if (i == null) {
      cuerpo = const [LinearProgressIndicator()];
    } else if (i.sinSalario) {
      cuerpo = [
        Text(
          'Sin salario fijado: no se puede calcular el descuento.',
          style: TextStyle(color: esquema.error, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        OutlinedButton.icon(
          onPressed: _fijarSalario,
          icon: const Icon(Icons.payments_outlined),
          label: const Text('Fijar salario'),
        ),
      ];
    } else {
      final dia = formatoLempiras(i.valorDia!);
      cuerpo = [
        Text(
          'Salario diario vigente: $dia'
          '${i.vigenteDesde == null ? '' : ' (desde ${fechaCorta(i.vigenteDesde!)})'}',
        ),
        const SizedBox(height: 4),
        Text(
          widget.causa == CausaDescuento.tardanza
              ? 'Compensada: sin descuento. No compensada: se descuenta '
                    '1 día = $dia'
              : 'Se descuenta 1 día = $dia',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        if (i.yaHayDescuentoEsaFecha) ...[
          const SizedBox(height: 4),
          Text(
            'Ya se descuenta un día por esta fecha '
            '(${fechaCorta(widget.asistencia.fecha)}); no se descuenta dos '
            'veces.',
            style: TextStyle(color: context.estados.tardeTexto),
          ),
        ],
      ];
    }
    return Card(
      color: esquema.surfaceContainerHigh,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.payments_outlined, size: 20),
                const SizedBox(width: 8),
                Text('Impacto en el pago', style: tema.textTheme.titleSmall),
              ],
            ),
            const SizedBox(height: 6),
            ...cuerpo,
          ],
        ),
      ),
    );
  }
}
