// lib/features/panel/panel_escritorio.dart
// Panel de escritorio (más de 1100 px): menú lateral fijo con el logo, el
// nombre del usuario, el botón de salir y las secciones del rol. Cada
// sección tiene su propio navegador, así los detalles se abren a la derecha
// sin tapar el menú. En el celular los paneles siguen como estaban.
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/marca.dart';
import '../auth/auth_service.dart';
import '../auth/boton_salir.dart';

class SeccionPanel {
  final String titulo;
  final IconData icono;
  final WidgetBuilder constructor;

  /// Contador opcional (por ejemplo, reportes por verificar).
  final ValueListenable<int>? insignia;

  /// true si la pantalla ya trae su propio Scaffold con barra.
  final bool traeBarra;

  /// Título de grupo que se muestra antes de esta sección.
  final String? grupo;

  const SeccionPanel({
    required this.titulo,
    required this.icono,
    required this.constructor,
    this.insignia,
    this.traeBarra = false,
    this.grupo,
  });
}

class PanelEscritorio extends StatefulWidget {
  final Perfil perfil;
  final String seccion;
  final List<SeccionPanel> secciones;

  const PanelEscritorio({
    super.key,
    required this.perfil,
    required this.seccion,
    required this.secciones,
  });

  @override
  State<PanelEscritorio> createState() => _PanelEscritorioState();
}

class _PanelEscritorioState extends State<PanelEscritorio> {
  int _actual = 0;
  final _visitadas = <int>{0};
  late final _navegadores = [
    for (final _ in widget.secciones) GlobalKey<NavigatorState>(),
  ];

  void _elegir(int i) {
    if (i == _actual) {
      // Tocar la sección abierta vuelve a su pantalla principal.
      _navegadores[i].currentState?.popUntil((r) => r.isFirst);
      return;
    }
    setState(() {
      _actual = i;
      _visitadas.add(i);
    });
  }

  Widget _contenido(int i) {
    final s = widget.secciones[i];
    return Navigator(
      key: _navegadores[i],
      onGenerateRoute: (_) => MaterialPageRoute<void>(
        builder: (ctx) => s.traeBarra
            ? s.constructor(ctx)
            : Scaffold(
                appBar: AppBar(
                  automaticallyImplyLeading: false,
                  title: Text(s.titulo),
                ),
                body: s.constructor(ctx),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      body: Row(
        children: [
          SizedBox(
            width: 272,
            child: Material(
              color: tema.colorScheme.surfaceContainerLow,
              child: SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Encabezado(perfil: widget.perfil, seccion: widget.seccion),
                    const Divider(height: 1),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        children: [
                          for (var i = 0; i < widget.secciones.length; i++)
                            ..._item(tema, i),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          VerticalDivider(width: 1, color: tema.colorScheme.outlineVariant),
          Expanded(
            child: IndexedStack(
              index: _actual,
              children: [
                for (var i = 0; i < widget.secciones.length; i++)
                  _visitadas.contains(i)
                      ? _contenido(i)
                      : const SizedBox.shrink(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _item(ThemeData tema, int i) {
    final s = widget.secciones[i];
    final sel = i == _actual;
    final colorTexto = sel
        ? tema.colorScheme.onSecondaryContainer
        : tema.colorScheme.onSurfaceVariant;
    Widget icono = Icon(s.icono, color: colorTexto);
    if (s.insignia != null) {
      icono = ValueListenableBuilder<int>(
        valueListenable: s.insignia!,
        builder: (_, n, hijo) =>
            Badge(isLabelVisible: n > 0, label: Text('$n'), child: hijo),
        child: icono,
      );
    }
    return [
      if (s.grupo != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 16, 6),
          child: Text(
            s.grupo!,
            style: tema.textTheme.labelMedium?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
        child: Material(
          color: sel ? tema.colorScheme.secondaryContainer : Colors.transparent,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _elegir(i),
            child: Semantics(
              selected: sel,
              button: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    icono,
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        s.titulo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tema.textTheme.labelLarge?.copyWith(
                          color: colorTexto,
                          fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ];
  }
}

class _Encabezado extends StatelessWidget {
  final Perfil perfil;
  final String seccion;

  const _Encabezado({required this.perfil, required this.seccion});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const LogoSgs(tamano: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'SGS 360 · $seccion',
                  style: tema.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: tema.colorScheme.primaryContainer,
                child: Icon(
                  Icons.person,
                  color: tema.colorScheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      perfil.nombreCompleto,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tema.textTheme.titleSmall,
                    ),
                    Text(perfil.rolLegible, style: tema.textTheme.bodySmall),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Cerrar sesión',
                icon: const Icon(Icons.logout),
                onPressed: () => confirmarSalir(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
