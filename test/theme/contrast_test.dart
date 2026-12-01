import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/theme/app_theme.dart';

/// WCAG contrast ratio between two colours.
double _ratio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Guards the accessibility work: text colours must stay readable (WCAG AA,
/// 4.5:1 for normal text) on every surface they are drawn on, in both
/// themes. If someone later "tweaks a shade", this fails instead of the
/// contrast silently slipping again.
void main() {
  const aa = 4.5;

  for (final entry in {
    'light': MeridianColors.light(),
    'dark': MeridianColors.dark(),
    'pinkPurple': MeridianColors.pinkPurple(),
  }.entries) {
    final c = entry.value;
    group('${entry.key} theme', () {
      final backgrounds = {'bg': c.bg, 'surface': c.surface};

      for (final bg in backgrounds.entries) {
        test('body text colours are readable on ${bg.key}', () {
          expect(_ratio(c.text, bg.value), greaterThanOrEqualTo(aa));
          expect(_ratio(c.textDim, bg.value), greaterThanOrEqualTo(aa));
          expect(_ratio(c.textFaint, bg.value), greaterThanOrEqualTo(aa));
        });

        test('text-safe accent colours are readable on ${bg.key}', () {
          expect(_ratio(c.primaryText, bg.value), greaterThanOrEqualTo(aa));
          expect(_ratio(c.dangerText, bg.value), greaterThanOrEqualTo(aa));
          expect(_ratio(c.successText, bg.value), greaterThanOrEqualTo(aa));
          expect(_ratio(c.warningText, bg.value), greaterThanOrEqualTo(aa));
        });
      }

      test('primaryText is readable on a selected chip (primaryBg)', () {
        expect(_ratio(c.primaryText, c.primaryBg), greaterThanOrEqualTo(aa));
      });

      test('button label (primaryInk) is readable on the primary fill', () {
        expect(_ratio(c.primaryInk, c.primary), greaterThanOrEqualTo(aa));
      });
    });
  }
}
