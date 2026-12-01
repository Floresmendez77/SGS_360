// lib/core/marca.dart
// Logo de SGS para usar dentro de la app (login, carga y encabezados).
import 'package:material_ui/material_ui.dart';

class LogoSgs extends StatelessWidget {
  final double tamano;

  const LogoSgs({super.key, this.tamano = 40});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(tamano * 0.22),
      child: Image.asset(
        'assets/icon/app_icon.png',
        width: tamano,
        height: tamano,
        fit: BoxFit.cover,
        semanticLabel: 'Logo SGS',
      ),
    );
  }
}
