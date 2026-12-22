import 'package:material_ui/material_ui.dart';

import '../core/ui/sb_theme.dart';
import '../core/ui/tokens.dart';

const brandGreen = Color(0xFF14503F);
const brandGold = Color(0xFFF2B632);

SbMode modeFor(Brightness brightness, bool sunMode) {
  if (sunMode) return SbMode.sun;
  return brightness == Brightness.dark ? SbMode.dark : SbMode.light;
}

ColorScheme schemeFor(SbTheme sb) {
  final c = sb.colors;
  return ColorScheme(
    brightness: sb.brightness,
    primary: c.primary,
    onPrimary: c.onPrimary,
    primaryContainer: c.primaryContainer,
    onPrimaryContainer: c.onPrimaryContainer,
    secondary: c.accent,
    onSecondary: c.onAccent,
    secondaryContainer: c.accentContainer,
    onSecondaryContainer: c.onAccentContainer,
    tertiary: c.warning,
    onTertiary: c.surface,
    tertiaryContainer: c.warningContainer,
    onTertiaryContainer: c.onWarningContainer,
    error: c.danger,
    onError: c.onDanger,
    errorContainer: c.dangerContainer,
    onErrorContainer: c.onDangerContainer,
    surface: c.surface,
    onSurface: c.ink,
    onSurfaceVariant: c.inkMuted,
    outline: c.lineStrong,
    outlineVariant: c.line,
    surfaceContainerLowest: c.surfaceRaised,
    surfaceContainerLow: c.surface,
    surfaceContainer: c.surfaceSunken,
    surfaceContainerHigh: c.surfaceSunken,
    surfaceContainerHighest: c.surfaceSunken,
    inverseSurface: c.inverseSurface,
    onInverseSurface: c.onInverseSurface,
    inversePrimary: c.primary,
    shadow: const Color(0xFF0F1A21),
    scrim: c.scrim,
    surfaceTint: const Color(0x00000000),
  );
}

ThemeData buildTheme({required Brightness brightness, bool sunMode = false}) {
  final mode = modeFor(brightness, sunMode);
  final sb = SbTheme.of(mode);
  final c = sb.colors;
  final scheme = schemeFor(sb);
  final textTheme = sb.text.toTextTheme();
  final minSize = Size(64, sb.target);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(SbRadius.s));
  final border = sb.borderWidth;

  OutlineInputBorder fieldBorder(Color color, [double? width]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(SbRadius.s),
    borderSide: BorderSide(color: color, width: width ?? border),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: sb.brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.background,
    canvasColor: c.surfaceRaised,
    fontFamily: sbFontFamily,
    textTheme: textTheme,
    primaryTextTheme: textTheme,
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    splashFactory: NoSplash.splashFactory,
    focusColor: c.focus.withValues(alpha: 0.16),
    hoverColor: c.ink.withValues(alpha: 0.04),
    highlightColor: c.ink.withValues(alpha: 0.08),
    dividerColor: c.line,
    extensions: [sb],
    dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: c.surface,
      foregroundColor: c.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      toolbarHeight: sb.sizing.appBar,
      titleTextStyle: sb.text.title,
      iconTheme: IconThemeData(color: c.ink, size: sb.iconSize),
      shape: Border(bottom: BorderSide(color: c.line)),
    ),
    iconTheme: IconThemeData(color: c.ink, size: sb.iconSize),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: minSize,
        shape: shape,
        textStyle: sb.text.label,
        backgroundColor: c.primary,
        foregroundColor: c.onPrimary,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        minimumSize: minSize,
        shape: shape,
        elevation: 0,
        textStyle: sb.text.label,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: minSize,
        shape: shape,
        textStyle: sb.text.label,
        foregroundColor: c.primary,
        side: BorderSide(color: c.lineStrong, width: border),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: minSize,
        shape: shape,
        textStyle: sb.text.label,
        foregroundColor: c.primary,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: Size(sb.target, sb.target)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: c.primary,
      foregroundColor: c.onPrimary,
      elevation: sb.isSun ? 0 : 2,
      extendedTextStyle: sb.text.label,
    ),
    listTileTheme: ListTileThemeData(
      minTileHeight: sb.isSun ? 64 : 56,
      iconColor: c.inkMuted,
      textColor: c.ink,
      titleTextStyle: sb.text.body,
      subtitleTextStyle: sb.text.bodySmall.copyWith(color: c.inkMuted),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      border: fieldBorder(c.lineStrong),
      enabledBorder: fieldBorder(c.lineStrong),
      focusedBorder: fieldBorder(c.focus, 2),
      errorBorder: fieldBorder(c.danger),
      focusedErrorBorder: fieldBorder(c.danger, 2),
      disabledBorder: fieldBorder(c.line),
      hintStyle: sb.text.body.copyWith(color: c.inkMuted),
      labelStyle: sb.text.bodySmall.copyWith(color: c.inkMuted),
      helperStyle: sb.text.caption.copyWith(color: c.inkMuted),
      errorStyle: sb.text.caption.copyWith(color: c.danger),
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: sb.isSun ? 18 : 14),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.surface,
      selectedColor: c.selected,
      labelStyle: sb.text.labelSmall,
      side: BorderSide(color: c.lineStrong, width: border),
      shape: shape,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: c.surfaceRaised,
      showDragHandle: true,
      dragHandleColor: c.lineStrong,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(SbRadius.l)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: sb.text.title,
      contentTextStyle: sb.text.body,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SbRadius.m),
        side: sb.isSun ? BorderSide(color: c.lineStrong, width: 2) : BorderSide.none,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.inverseSurface,
      contentTextStyle: sb.text.bodySmall.copyWith(color: c.onInverseSurface),
      actionTextColor: c.accent,
      behavior: SnackBarBehavior.floating,
      shape: shape,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.onPrimary : c.lineStrong,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.primary : c.surfaceSunken,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.primary : c.lineStrong,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.primary : Colors.transparent,
      ),
      checkColor: WidgetStatePropertyAll(c.onPrimary),
      side: BorderSide(color: c.lineStrong, width: 2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.primary : c.lineStrong,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.primary,
      linearTrackColor: c.surfaceSunken,
      circularTrackColor: c.surfaceSunken,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: c.inverseSurface,
        borderRadius: BorderRadius.circular(SbRadius.xs),
      ),
      textStyle: sb.text.caption.copyWith(color: c.onInverseSurface),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      textStyle: sb.text.body,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SbRadius.m),
        side: BorderSide(color: c.line),
      ),
    ),
  );
}
