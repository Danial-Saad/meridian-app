import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/models/ambient_sound.dart';

void main() {
  test('every built-in sound is a real Ogg file of a sensible size', () {
    for (final sound in AmbientSound.values) {
      final file = File(sound.asset);
      expect(file.existsSync(), isTrue, reason: '${sound.asset} is missing');
      final bytes = file.readAsBytesSync();
      expect(String.fromCharCodes(bytes.sublist(0, 4)), 'OggS',
          reason: '${sound.asset} is not an Ogg file');
      expect(bytes.length, inInclusiveRange(50 * 1024, 2 * 1024 * 1024),
          reason: '${sound.asset} is ${bytes.length} bytes');
    }
  });

  test('pubspec ships the sounds folder', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('- assets/sounds/'));
  });

  test('nothing sits in assets/sounds without an AmbientSound entry', () {
    // Everything in that folder is bundled into the app.
    final onDisk = Directory('assets/sounds')
        .listSync()
        .map((e) => e.uri.pathSegments.last)
        .toSet();
    final known = AmbientSound.values.map((s) => s.asset.split('/').last).toSet();
    expect(onDisk, known,
        reason: 'add an AmbientSound entry (and a label) for new files, '
            'or delete the unused ones');
  });
}
