import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

const sbFontFamily = 'AtkinsonHyperlegibleNext';
const sbMonoFamily = 'AtkinsonHyperlegibleMono';

enum SbMode { light, dark, sun }

final class SbText {
  SbText._({
    required this.display,
    required this.headline,
    required this.title,
    required this.titleSmall,
    required this.body,
    required this.bodySmall,
    required this.label,
    required this.labelSmall,
    required this.caption,
    required this.mono,
    required this.metric,
  });

  factory SbText.build({required Color ink, required bool sun}) {
    TextStyle make(SbTypeToken t) {
      final weight = t.mono
          ? t.weight
          : sun
          ? (t.weight + 100).clamp(100, 700)
          : t.weight;
      return TextStyle(
        fontFamily: t.mono ? sbMonoFamily : sbFontFamily,
        fontSize: t.size,
        height: t.height / t.size,
        fontWeight: FontWeight.values[(weight ~/ 100) - 1],
        color: ink,
        letterSpacing: 0,
        leadingDistribution: TextLeadingDistribution.even,
        fontFeatures: t.tabular ? const [FontFeature.tabularFigures()] : null,
      );
    }

    return SbText._(
      display: make(SbTypeScale.display),
      headline: make(SbTypeScale.headline),
      title: make(SbTypeScale.title),
      titleSmall: make(SbTypeScale.titleSmall),
      body: make(SbTypeScale.body),
      bodySmall: make(SbTypeScale.bodySmall),
      label: make(SbTypeScale.label),
      labelSmall: make(SbTypeScale.labelSmall),
      caption: make(SbTypeScale.caption),
      mono: make(SbTypeScale.mono),
      metric: make(SbTypeScale.metric),
    );
  }

  final TextStyle display;
  final TextStyle headline;
  final TextStyle title;
  final TextStyle titleSmall;
  final TextStyle body;
  final TextStyle bodySmall;
  final TextStyle label;
  final TextStyle labelSmall;
  final TextStyle caption;
  final TextStyle mono;
  final TextStyle metric;

  TextTheme toTextTheme() => TextTheme(
    displayLarge: display,
    displayMedium: display,
    displaySmall: display,
    headlineLarge: headline,
    headlineMedium: headline,
    headlineSmall: headline,
    titleLarge: title,
    titleMedium: titleSmall,
    titleSmall: label,
    bodyLarge: body,
    bodyMedium: body,
    bodySmall: bodySmall,
    labelLarge: label,
    labelMedium: labelSmall,
    labelSmall: caption,
  );
}

class SbTheme extends ThemeExtension<SbTheme> {
  SbTheme._(this.mode, this.colors, this.sizing, this.text);

  factory SbTheme.of(SbMode mode) {
    final colors = switch (mode) {
      SbMode.light => SbColors.light,
      SbMode.dark => SbColors.dark,
      SbMode.sun => SbColors.sun,
    };
    return SbTheme._(
      mode,
      colors,
      mode == SbMode.sun ? SbSizing.sun : SbSizing.regular,
      SbText.build(ink: colors.ink, sun: mode == SbMode.sun),
    );
  }

  final SbMode mode;
  final SbColors colors;
  final SbSizing sizing;
  final SbText text;

  bool get isSun => mode == SbMode.sun;
  bool get isDark => mode == SbMode.dark;
  Brightness get brightness => isDark ? Brightness.dark : Brightness.light;
  double get target => sizing.target;
  double get margin => sizing.margin;
  double get borderWidth => sizing.border;
  double get iconSize => sizing.icon;

  Color speciesColor(String? code) {
    final s = SbSpecies.of(code);
    return isDark ? s.fillDark : s.fill;
  }

  Color onSpecies(String? code) => isDark ? colors.onAccent : const Color(0xFFFFFFFF);

  List<BoxShadow> get floatShadow => isSun
      ? const []
      : const [BoxShadow(color: Color(0x2E0F1A21), offset: Offset(0, 2), blurRadius: 8)];

  @override
  SbTheme copyWith() => this;

  @override
  SbTheme lerp(ThemeExtension<SbTheme>? other, double t) {
    if (other is! SbTheme) return this;
    return t < 0.5 ? this : other;
  }
}

extension SbContext on BuildContext {
  SbTheme get sb => Theme.of(this).extension<SbTheme>() ?? SbTheme.of(SbMode.light);
}

Duration sbDuration(BuildContext context, int milliseconds) {
  return MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : Duration(milliseconds: milliseconds);
}

bool sbReduceMotion(BuildContext context) => MediaQuery.disableAnimationsOf(context);
