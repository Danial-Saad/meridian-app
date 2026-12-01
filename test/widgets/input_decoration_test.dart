import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/theme/app_theme.dart';
import 'package:meridian/widgets/shared/field_label.dart';

void main() {
  for (final entry in {
    'light': MeridianColors.light(),
    'dark': MeridianColors.dark(),
  }.entries) {
    final c = entry.value;

    group('mrdInputDecoration (${entry.key})', () {
      Color borderOf(InputBorder? b) => (b! as OutlineInputBorder).borderSide.color;

      test('normal field: neutral border, brand colour when focused', () {
        final d = mrdInputDecoration(c, hint: 'x');
        expect(borderOf(d.enabledBorder), c.border);
        expect(borderOf(d.focusedBorder), c.primary);
        expect(d.fillColor, c.surface);
      });

      test('error field: red box all around, even while focused', () {
        final d = mrdInputDecoration(c, error: true);
        expect(borderOf(d.border), c.danger);
        expect(borderOf(d.enabledBorder), c.danger);
        expect(borderOf(d.focusedBorder), c.danger);
        // Thicker than the normal 1 px border, so it reads as a box.
        expect((d.enabledBorder! as OutlineInputBorder).borderSide.width,
            greaterThan(1.2));
        // A faint red wash, not the plain surface colour.
        expect(d.fillColor, isNot(c.surface));
      });
    });
  }
}
