import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Catches a typo in an illustration path (which would otherwise only show
/// up as an empty gap on that one screen at runtime) and a forgotten asset.
void main() {
  test('every illustration referenced in lib/ exists on disk and is declared',
      () {
    final pattern = RegExp(r'assets/illustrations/[A-Za-z0-9_]+\.(svg|png|webp)');
    final referenced = <String>{};
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is File && entity.path.endsWith('.dart')) {
        referenced.addAll(
            pattern.allMatches(entity.readAsStringSync()).map((m) => m[0]!));
      }
    }

    expect(referenced, isNotEmpty);
    for (final path in referenced) {
      expect(File(path).existsSync(), isTrue, reason: '$path is missing');
    }

    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('assets/illustrations/'),
        reason: 'the folder must be listed under flutter: assets:');
  });

  test('every SVG file has a viewBox and no embedded raster image', () {
    for (final f in Directory('assets/illustrations').listSync()) {
      if (f is! File || !f.path.endsWith('.svg')) continue;
      final text = f.readAsStringSync();
      expect(text, contains('viewBox'), reason: '${f.path} has no viewBox');
      expect(text, isNot(contains('<image')),
          reason: '${f.path} embeds a bitmap (will not recolour or scale)');
    }
  });
}
