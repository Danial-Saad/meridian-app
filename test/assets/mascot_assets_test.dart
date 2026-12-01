import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Alex, the Meridian mascot, ships as bitmap artwork. Keep it light: every
/// extra 100 KB lands in every user's download.
void main() {
  const mascots = [
    'mascot_welcome',
    'mascot_tasks',
    'mascot_habits',
    'mascot_resources',
    'mascot_analytics',
  ];

  test('every Alex picture exists as a WebP', () {
    for (final name in mascots) {
      expect(File('assets/illustrations/$name.webp').existsSync(), isTrue,
          reason: '$name.webp is missing');
    }
  });

  test('bitmap illustrations stay small', () {
    const limit = 250 * 1024;
    for (final f in Directory('assets/illustrations').listSync()) {
      if (f is! File) continue;
      final p = f.path;
      if (!(p.endsWith('.webp') || p.endsWith('.png') || p.endsWith('.jpg'))) {
        continue;
      }
      expect(f.lengthSync(), lessThan(limit),
          reason: '$p is ${f.lengthSync() ~/ 1024} KB');
    }
  });
}
