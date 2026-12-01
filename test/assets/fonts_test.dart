import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// google_fonts runs with runtime fetching disabled (the release app has no
/// INTERNET permission), so every weight it may ask for MUST be bundled, or
/// that language crashes with "font not found". This guards the files for
/// each of the three language families.
void main() {
  const families = {
    'Poppins': 'English / Russian fallback',
    'Cairo': 'Arabic',
    'Montserrat': 'Russian (Cyrillic)',
  };
  const weights = ['Regular', 'Medium', 'SemiBold', 'Bold'];

  for (final family in families.keys) {
    for (final weight in weights) {
      test('$family-$weight.ttf is bundled and not empty', () {
        final file = File('google_fonts/$family-$weight.ttf');
        expect(file.existsSync(), isTrue, reason: '${file.path} is missing');
        expect(file.lengthSync(), greaterThan(10 * 1024));
      });
    }

    test('$family has its licence file next to it', () {
      expect(File('google_fonts/OFL-$family.txt').existsSync(), isTrue);
    });
  }

  test('the google_fonts folder is declared as an asset', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('- google_fonts/'));
  });
}
