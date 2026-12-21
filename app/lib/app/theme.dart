import 'package:material_ui/material_ui.dart';

const brandBrown = Color(0xFF14503F);
const brandOcher = Color(0xFFF2B632);

const _ink = Color(0xFF0F1A21);
const _paper = Color(0xFFFBF6E6);

ColorScheme _scheme(Brightness brightness, bool sunMode) {
  if (brightness == Brightness.light) {
    return ColorScheme(
      brightness: brightness,
      primary: sunMode ? const Color(0xFF0E3A2D) : brandBrown,
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFCFE6DA),
      onPrimaryContainer: const Color(0xFF082E23),
      secondary: brandOcher,
      onSecondary: _ink,
      secondaryContainer: const Color(0xFFF7E8BE),
      onSecondaryContainer: const Color(0xFF14313A),
      tertiary: const Color(0xFF8A5A00),
      onTertiary: Colors.white,
      tertiaryContainer: const Color(0xFFFFE2A8),
      onTertiaryContainer: const Color(0xFF3F2800),
      error: sunMode ? const Color(0xFF8C1A14) : const Color(0xFFB3261E),
      onError: Colors.white,
      errorContainer: const Color(0xFFFFDAD6),
      onErrorContainer: const Color(0xFF410002),
      surface: sunMode ? const Color(0xFFFFFDF5) : _paper,
      onSurface: sunMode ? Colors.black : _ink,
      onSurfaceVariant: sunMode ? const Color(0xFF2E4350) : const Color(0xFF4C6472),
      outline: sunMode ? _ink : const Color(0xFF5F7584),
      outlineVariant: const Color(0xFFD9CFA8),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF7F0DB),
      surfaceContainer: const Color(0xFFF3EBD0),
      surfaceContainerHigh: const Color(0xFFEEE5C6),
      surfaceContainerHighest: const Color(0xFFE8DEBC),
      inverseSurface: const Color(0xFF14313A),
      onInverseSurface: _paper,
      inversePrimary: const Color(0xFF7FD1B3),
      shadow: Colors.black,
      scrim: Colors.black,
      surfaceTint: brandBrown,
    );
  }
  return ColorScheme(
    brightness: brightness,
    primary: sunMode ? const Color(0xFFA8E6CC) : const Color(0xFF7FD1B3),
    onPrimary: const Color(0xFF06241B),
    primaryContainer: brandBrown,
    onPrimaryContainer: const Color(0xFFD3F0E3),
    secondary: brandOcher,
    onSecondary: _ink,
    secondaryContainer: const Color(0xFF5A4410),
    onSecondaryContainer: const Color(0xFFFFE9B0),
    tertiary: const Color(0xFFFFC857),
    onTertiary: const Color(0xFF2B1B00),
    tertiaryContainer: const Color(0xFF5E3F00),
    onTertiaryContainer: const Color(0xFFFFE2A8),
    error: const Color(0xFFFFB4AB),
    onError: const Color(0xFF690005),
    errorContainer: const Color(0xFF93000A),
    onErrorContainer: const Color(0xFFFFDAD6),
    surface: sunMode ? const Color(0xFF05090C) : const Color(0xFF101C22),
    onSurface: sunMode ? Colors.white : const Color(0xFFF2EEDC),
    onSurfaceVariant: sunMode ? const Color(0xFFD5E1E8) : const Color(0xFFB3C4CE),
    outline: sunMode ? const Color(0xFFE8EEF2) : const Color(0xFF8095A2),
    outlineVariant: const Color(0xFF34464F),
    surfaceContainerLowest: const Color(0xFF0A1318),
    surfaceContainerLow: const Color(0xFF15232A),
    surfaceContainer: const Color(0xFF1A2A32),
    surfaceContainerHigh: const Color(0xFF21333C),
    surfaceContainerHighest: const Color(0xFF293C46),
    inverseSurface: _paper,
    onInverseSurface: _ink,
    inversePrimary: brandBrown,
    shadow: Colors.black,
    scrim: Colors.black,
    surfaceTint: const Color(0xFF7FD1B3),
  );
}

const _regularTarget = 48.0;
const sunTarget = 56.0;

ThemeData buildTheme({required Brightness brightness, bool sunMode = false}) {
  final scheme = _scheme(brightness, sunMode);
  final target = sunMode ? sunTarget : _regularTarget;
  final minSize = Size(64, target);
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
  );
  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: brightness == Brightness.light ? scheme.primary : scheme.surfaceContainer,
      foregroundColor: brightness == Brightness.light ? scheme.onPrimary : scheme.onSurface,
      surfaceTintColor: Colors.transparent,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainer,
      indicatorColor: scheme.secondary,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? scheme.onSecondary : scheme.onSurfaceVariant,
        ),
      ),
      height: sunMode ? 80 : 72,
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(
          fontSize: 12,
          fontWeight: sunMode ? FontWeight.w700 : FontWeight.w500,
          color: scheme.onSurface,
        ),
      ),
    ),
    textTheme: sunMode
        ? base.textTheme.copyWith(
            bodyLarge: base.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
            bodyMedium: base.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            labelLarge: base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
          )
        : base.textTheme,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: minSize),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: minSize,
        side: sunMode ? BorderSide(color: scheme.outline, width: 2) : null,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: minSize),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: Size(target, target)),
    ),
    listTileTheme: ListTileThemeData(minTileHeight: target),
    inputDecorationTheme: InputDecorationTheme(
      border: const OutlineInputBorder(),
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: scheme.outline, width: sunMode ? 2 : 1),
      ),
      contentPadding: EdgeInsets.symmetric(
        horizontal: 16,
        vertical: sunMode ? 18 : 14,
      ),
    ),
  );
}
