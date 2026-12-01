// lib/core/tema.dart
// Tema único de la app con los colores del logo SGS, y colores de estado
// reutilizables (asistió / tardó / no asistió / neutro).
import 'package:material_ui/material_ui.dart';

/// Colores de marca tomados del logo.
abstract final class ColoresSgs {
  /// Azul del escudo y de la cinta (dominante).
  static const azul = Color(0xFF1E4FA3);

  /// Celeste del fondo del logo.
  static const celeste = Color(0xFF63B1E1);

  /// Amarillo de las letras "SGS" y las estrellas (acento).
  static const amarillo = Color(0xFFFFD100);
}

/// Colores con significado. Cada uno trae su versión fuerte ([ok], [tarde],
/// [alerta], [neutro]) para texto e íconos, y su versión suave (`...Fondo`)
/// con el texto que va encima (`...Texto`) para chips y tarjetas.
///
/// - ok (verde): asistió, completa, cumple.
/// - tarde (naranja): tardó, pendiente de revisar.
/// - alerta (rojo): no asistió, incompleta, alerta.
/// - neutro (gris): pendiente, sin dato.
@immutable
class ColoresEstado extends ThemeExtension<ColoresEstado> {
  final Color ok, okFondo, okTexto;
  final Color tarde, tardeFondo, tardeTexto;
  final Color alerta, alertaFondo, alertaTexto;
  final Color neutro, neutroFondo, neutroTexto;

  const ColoresEstado({
    required this.ok,
    required this.okFondo,
    required this.okTexto,
    required this.tarde,
    required this.tardeFondo,
    required this.tardeTexto,
    required this.alerta,
    required this.alertaFondo,
    required this.alertaTexto,
    required this.neutro,
    required this.neutroFondo,
    required this.neutroTexto,
  });

  static const claro = ColoresEstado(
    ok: Color(0xFF2E7D32),
    okFondo: Color(0xFFDCEFDC),
    okTexto: Color(0xFF1B5E20),
    tarde: Color(0xFFE65100),
    tardeFondo: Color(0xFFFFE0B2),
    tardeTexto: Color(0xFF8A3A00),
    alerta: Color(0xFFC62828),
    alertaFondo: Color(0xFFFFDAD6),
    alertaTexto: Color(0xFF8C1D18),
    neutro: Color(0xFF616161),
    neutroFondo: Color(0xFFE6E8EC),
    neutroTexto: Color(0xFF44474E),
  );

  static const oscuro = ColoresEstado(
    ok: Color(0xFF81C784),
    okFondo: Color(0xFF1E4620),
    okTexto: Color(0xFFC8E6C9),
    tarde: Color(0xFFFFB74D),
    tardeFondo: Color(0xFF5A2E00),
    tardeTexto: Color(0xFFFFE0B2),
    alerta: Color(0xFFFF8A80),
    alertaFondo: Color(0xFF6B1A16),
    alertaTexto: Color(0xFFFFDAD6),
    neutro: Color(0xFFBDBDBD),
    neutroFondo: Color(0xFF3A3D42),
    neutroTexto: Color(0xFFE0E2E8),
  );

  @override
  ColoresEstado copyWith() => this;

  @override
  ColoresEstado lerp(ColoresEstado? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return ColoresEstado(
      ok: l(ok, other.ok),
      okFondo: l(okFondo, other.okFondo),
      okTexto: l(okTexto, other.okTexto),
      tarde: l(tarde, other.tarde),
      tardeFondo: l(tardeFondo, other.tardeFondo),
      tardeTexto: l(tardeTexto, other.tardeTexto),
      alerta: l(alerta, other.alerta),
      alertaFondo: l(alertaFondo, other.alertaFondo),
      alertaTexto: l(alertaTexto, other.alertaTexto),
      neutro: l(neutro, other.neutro),
      neutroFondo: l(neutroFondo, other.neutroFondo),
      neutroTexto: l(neutroTexto, other.neutroTexto),
    );
  }
}

extension ColoresEstadoContexto on BuildContext {
  /// Colores de estado del tema actual: `context.estados.ok`, etc.
  ColoresEstado get estados =>
      Theme.of(this).extension<ColoresEstado>() ?? ColoresEstado.claro;
}

ThemeData temaClaro() => _tema(Brightness.light);

ThemeData temaOscuro() => _tema(Brightness.dark);

ThemeData _tema(Brightness brillo) {
  final oscuro = brillo == Brightness.dark;
  final base = ColorScheme.fromSeed(
    seedColor: ColoresSgs.azul,
    brightness: brillo,
  );
  final esquema = oscuro
      ? base
      : base.copyWith(
          primary: ColoresSgs.azul,
          onPrimary: Colors.white,
          secondary: const Color(0xFF2F7FB8),
          error: ColoresEstado.claro.alerta,
          errorContainer: ColoresEstado.claro.alertaFondo,
          onErrorContainer: ColoresEstado.claro.alertaTexto,
          surface: const Color(0xFFF7F9FC),
        );
  const radio = 12.0;
  final redondeado = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(radio),
  );
  const botonPadding = EdgeInsets.symmetric(horizontal: 20, vertical: 14);

  return ThemeData(
    useMaterial3: true,
    colorScheme: esquema,
    scaffoldBackgroundColor: esquema.surface,
    extensions: [oscuro ? ColoresEstado.oscuro : ColoresEstado.claro],
    appBarTheme: AppBarTheme(
      backgroundColor: oscuro ? esquema.surfaceContainer : ColoresSgs.azul,
      foregroundColor: oscuro ? esquema.onSurface : Colors.white,
      elevation: 0,
      scrolledUnderElevation: 2,
      centerTitle: false,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: oscuro ? esquema.primary : Colors.white,
      unselectedLabelColor: oscuro
          ? esquema.onSurfaceVariant
          : Colors.white.withValues(alpha: 0.75),
      indicatorColor: oscuro ? esquema.primary : ColoresSgs.amarillo,
      indicatorSize: TabBarIndicatorSize.tab,
      dividerColor: Colors.transparent,
      labelStyle: const TextStyle(fontWeight: FontWeight.w600),
    ),
    navigationBarTheme: NavigationBarThemeData(
      indicatorColor: esquema.primaryContainer,
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: redondeado,
        padding: botonPadding,
        minimumSize: const Size(64, 48),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: redondeado,
        padding: botonPadding,
        minimumSize: const Size(64, 48),
        side: BorderSide(color: esquema.outline),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(shape: redondeado, padding: botonPadding),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(shape: redondeado),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: oscuro ? esquema.surfaceContainer : Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radio),
        side: BorderSide(color: esquema.outlineVariant),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: oscuro ? esquema.surfaceContainerHigh : Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(radio)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radio),
        borderSide: BorderSide(color: esquema.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radio),
        borderSide: BorderSide(color: esquema.primary, width: 2),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      labelStyle: const TextStyle(fontWeight: FontWeight.w500),
    ),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: redondeado,
    ),
    listTileTheme: ListTileThemeData(shape: redondeado),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: oscuro ? esquema.primaryContainer : ColoresSgs.azul,
      foregroundColor: oscuro ? esquema.onPrimaryContainer : Colors.white,
    ),
  );
}
