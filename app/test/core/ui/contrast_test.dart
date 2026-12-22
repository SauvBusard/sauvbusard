import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/ui/tokens.dart';

double _channel(double v) =>
    v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();

double luminance(Color c) =>
    0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b);

double contrast(Color a, Color b) {
  final la = luminance(a);
  final lb = luminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

typedef _Pair = (String name, Color fg, Color bg, double min);

List<_Pair> _themePairs(SbColors c, {required double text, required double ui}) {
  return [
    ('ink/background', c.ink, c.background, text),
    ('ink/surface', c.ink, c.surface, text),
    ('ink/surfaceSunken', c.ink, c.surfaceSunken, text),
    ('ink/surfaceRaised', c.ink, c.surfaceRaised, text),
    ('inkMuted/background', c.inkMuted, c.background, text),
    ('inkMuted/surface', c.inkMuted, c.surface, text),
    ('inkMuted/surfaceSunken', c.inkMuted, c.surfaceSunken, text),
    ('inkMuted/surfaceRaised', c.inkMuted, c.surfaceRaised, text),
    ('lineStrong/background', c.lineStrong, c.background, ui),
    ('lineStrong/surface', c.lineStrong, c.surface, ui),
    ('onPrimary/primary', c.onPrimary, c.primary, text),
    ('primary/background', c.primary, c.background, text),
    ('primary/surface', c.primary, c.surface, text),
    ('primary/surfaceSunken', c.primary, c.surfaceSunken, text),
    ('onPrimaryContainer/primaryContainer', c.onPrimaryContainer, c.primaryContainer, text),
    ('primary/primaryContainer', c.primary, c.primaryContainer, text),
    ('ink/primaryContainer', c.ink, c.primaryContainer, text),
    ('onSelected/selected', c.onSelected, c.selected, text),
    ('onAccent/accent', c.onAccent, c.accent, text),
    ('ink/accentContainer', c.ink, c.accentContainer, text),
    ('onAccentContainer/accentContainer', c.onAccentContainer, c.accentContainer, text),
    ('danger/background', c.danger, c.background, text),
    ('danger/surface', c.danger, c.surface, text),
    ('onDanger/danger', c.onDanger, c.danger, text),
    ('onDangerContainer/dangerContainer', c.onDangerContainer, c.dangerContainer, text),
    ('danger/dangerContainer', c.danger, c.dangerContainer, text),
    ('warning/background', c.warning, c.background, text),
    ('warning/surface', c.warning, c.surface, text),
    ('onWarningContainer/warningContainer', c.onWarningContainer, c.warningContainer, text),
    ('inkMuted/warningContainer', c.inkMuted, c.warningContainer, text),
    ('info/background', c.info, c.background, text),
    ('info/surface', c.info, c.surface, text),
    ('onInfoContainer/infoContainer', c.onInfoContainer, c.infoContainer, text),
    ('focus/background', c.focus, c.background, ui),
    ('focus/surface', c.focus, c.surface, ui),
    ('onInverseSurface/inverseSurface', c.onInverseSurface, c.inverseSurface, text),
    ('accent/inverseSurface', c.accent, c.inverseSurface, text),
  ];
}

void main() {
  group('couleurs de thème', () {
    for (final entry in {
      'clair': (SbColors.light, 4.5, 3.0),
      'sombre': (SbColors.dark, 4.5, 3.0),
      'plein soleil': (SbColors.sun, 7.0, 3.0),
    }.entries) {
      group(entry.key, () {
        final (colors, text, ui) = entry.value;
        for (final (name, fg, bg, min) in _themePairs(colors, text: text, ui: ui)) {
          final skip = entry.key == 'sombre' && name == 'accent/inverseSurface';
          test(name, () {
            expect(contrast(fg, bg), greaterThanOrEqualTo(min), reason: '$name < $min');
          }, skip: skip ? 'sans objet en sombre' : null);
        }
      });
    }
  });

  group('valeurs de la spécification', () {
    final light = SbColors.light;
    final dark = SbColors.dark;
    final sun = SbColors.sun;
    final cases = <String, (Color, Color, double)>{
      'clair ink/background': (light.ink, light.background, 16.32),
      'clair ink/surface': (light.ink, light.surface, 17.20),
      'clair inkMuted/background': (light.inkMuted, light.background, 5.76),
      'clair lineStrong/surface': (light.lineStrong, light.surface, 4.56),
      'clair onPrimary/primary': (light.onPrimary, light.primary, 9.34),
      'clair onAccent/accent': (light.onAccent, light.accent, 9.67),
      'clair danger/background': (light.danger, light.background, 6.05),
      'clair warning/background': (light.warning, light.background, 5.48),
      'clair info/background': (light.info, light.background, 6.48),
      'sombre ink/background': (dark.ink, dark.background, 15.22),
      'sombre inkMuted/background': (dark.inkMuted, dark.background, 8.92),
      'sombre primary/background': (dark.primary, dark.background, 9.81),
      'sombre danger/background': (dark.danger, dark.background, 10.39),
      'sombre warning/background': (dark.warning, dark.background, 10.83),
      'sombre info/background': (dark.info, dark.background, 9.50),
      'soleil ink/background': (sun.ink, sun.background, 21.00),
      'soleil inkMuted/background': (sun.inkMuted, sun.background, 12.62),
      'soleil primary/background': (sun.primary, sun.background, 12.64),
      'soleil selected/ink': (sun.ink, sun.selected, 16.20),
      'soleil danger/background': (sun.danger, sun.background, 9.24),
      'soleil warning/background': (sun.warning, sun.background, 10.19),
      'soleil info/background': (sun.info, sun.background, 11.15),
    };
    for (final e in cases.entries) {
      test(e.key, () {
        final (fg, bg, expected) = e.value;
        expect(contrast(fg, bg), closeTo(expected, 0.02));
      });
    }
  });

  group('espèces', () {
    for (final s in SbSpecies.all.values) {
      test('${s.code} blanc sur remplissage', () {
        expect(contrast(const Color(0xFFFFFFFF), s.fill), greaterThanOrEqualTo(4.5));
      });
      test('${s.code} remplissage sur papier', () {
        expect(contrast(s.fill, SbColors.light.background), greaterThanOrEqualTo(4.5));
      });
      test('${s.code} variante sombre sur fond sombre', () {
        expect(contrast(s.fillDark, SbColors.dark.background), greaterThanOrEqualTo(4.5));
        expect(contrast(s.fillDark, SbColors.dark.surface), greaterThanOrEqualTo(4.5));
      });
    }
  });

  group('statuts de nid', () {
    for (final s in SbNestStatus.all.values) {
      test('${s.code} glyphe sur fond', () {
        expect(contrast(s.glyph, s.fill), greaterThanOrEqualTo(4.5));
      });
      test('${s.code} marqueur sur papier', () {
        final edge = s.border ?? s.fill;
        expect(contrast(edge, SbColors.light.background), greaterThanOrEqualTo(3.0));
      });
    }
  });

  group('niveaux', () {
    for (final e in SbLevels.all.entries) {
      if (e.value.fill == null) continue;
      test(e.key, () {
        expect(contrast(e.value.text!, e.value.fill!), greaterThanOrEqualTo(4.5));
      });
    }
  });
}
