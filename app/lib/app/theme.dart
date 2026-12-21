import 'package:material_ui/material_ui.dart';

const brandBrown = Color(0xFF7A4E2D);
const brandOcher = Color(0xFFE8A33D);

const _regularTarget = 48.0;
const sunTarget = 56.0;

ThemeData buildTheme({required Brightness brightness, bool sunMode = false}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: brandBrown,
    brightness: brightness,
    contrastLevel: sunMode ? 1.0 : 0.0,
  ).copyWith(secondary: brandOcher);
  final target = sunMode ? sunTarget : _regularTarget;
  final minSize = Size(64, target);
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
  );
  return base.copyWith(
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
    navigationBarTheme: NavigationBarThemeData(
      height: sunMode ? 80 : 72,
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(
          fontSize: 12,
          fontWeight: sunMode ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    ),
  );
}
