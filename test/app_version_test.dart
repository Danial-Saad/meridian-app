import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/constants.dart';

void main() {
  test('the version shown in About matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(r'^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$', multiLine: true)
        .firstMatch(pubspec);
    expect(match, isNotNull, reason: 'pubspec.yaml has no version: x.y.z+N line');
    expect(kAppVersionName, match!.group(1),
        reason: 'update kAppVersionName in lib/constants.dart');
    expect(kAppBuildNumber, int.parse(match.group(2)!),
        reason: 'update kAppBuildNumber in lib/constants.dart');
  });

  test('the Android package name is the same everywhere it is written', () {
    const id = 'com.danialsaad.meridian';
    final gradle =
        File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('namespace = "$id"'));
    expect(gradle, contains('applicationId = "$id"'));
    final activity = File('android/app/src/main/kotlin/com/danialsaad/meridian/MainActivity.kt')
        .readAsStringSync();
    expect(activity, contains('package $id'));
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('$id.MainActivity'));
  });
}
