import 'dart:math' as math;

import 'package:flutter/painting.dart' show Color;
import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/theme/app_theme.dart';
import 'package:meridian/theme/surfaces.dart';

double _ratio(Color c1, Color c2) {
  final la = c1.computeLuminance();
  final lb = c2.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  final light = MeridianColors.light();
  final dark = MeridianColors.dark();

  group('card surfaces', () {
    test('the hairline is gentler than the full-strength border, in both themes', () {
      // Contrast against the card colour: lower = quieter.
      expect(_ratio(light.softBorder, light.surface),
          lessThan(_ratio(light.border, light.surface)));
      expect(_ratio(dark.softBorder, dark.surface),
          lessThan(_ratio(dark.border, dark.surface)));
    });

    test('light cards lift with a shadow, dark cards (which cannot) do not', () {
      expect(light.softShadow, isNotEmpty);
      expect(dark.softShadow, isEmpty);
    });

    test('tint is a transparent version of the colour, stronger on dark', () {
      final l = light.tint(light.primary);
      final d = dark.tint(dark.primary);
      expect(l.a, lessThan(d.a));
      expect(l.a, greaterThan(0));
      expect(d.a, lessThan(0.5));
    });
  });

  group('eye comfort', () {
    test('dark text is no longer pure-white glare but still very readable', () {
      expect(dark.text.computeLuminance(), lessThan(0.88));
      expect(_ratio(dark.text, dark.bg), greaterThan(12));
    });

    test('the light page is slightly softer than the cards sitting on it', () {
      expect(light.bg.computeLuminance(), lessThan(light.surface.computeLuminance()));
    });
  });
}
