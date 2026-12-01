import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/theme/app_theme.dart';
import 'package:meridian/widgets/shared/themed_svg.dart';

void main() {
  const svg = '<svg>'
      '<path fill="#6c63ff"/>'
      '<path fill="#fff"/>'
      '<path fill="#e6e6e6"/>'
      '<path fill="#abcdef"/>'
      '</svg>';

  group('ThemedSvg.recolor', () {
    test('light theme: the purple becomes the primary colour, the rest stays',
        () {
      final out = ThemedSvg.recolor(svg, MeridianColors.light());
      expect(out, isNot(contains('#6c63ff')));
      expect(out, contains('"#0ea5e9"')); // light primary 0xFF0EA5E9
      expect(out, contains('"#fff"'));
      expect(out, contains('"#e6e6e6"'));
    });

    test('dark theme: purple -> dark primary, light greys -> slate tones', () {
      final out = ThemedSvg.recolor(svg, MeridianColors.dark());
      expect(out, contains('"#3b82f6"')); // dark primary 0xFF3B82F6
      expect(out, isNot(contains('"#fff"')));
      expect(out, contains('"#1E293B"'));
      expect(out, isNot(contains('"#e6e6e6"')));
      expect(out, contains('"#334155"'));
    });

    test('a colour it does not know is never touched', () {
      expect(ThemedSvg.recolor(svg, MeridianColors.light()),
          contains('"#abcdef"'));
      expect(ThemedSvg.recolor(svg, MeridianColors.dark()),
          contains('"#abcdef"'));
    });

    test('an SVG without any known colour comes back unchanged', () {
      const plain = '<svg><path fill="#123456"/></svg>';
      expect(ThemedSvg.recolor(plain, MeridianColors.light()), plain);
      expect(ThemedSvg.recolor(plain, MeridianColors.dark()), plain);
    });
  });
}
