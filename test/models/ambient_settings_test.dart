import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/models/ambient_sound.dart';
import 'package:meridian/models/domain.dart';

void main() {
  group('UserSettings ambient fields', () {
    test('default to off, default volume, no song', () {
      final s = UserSettings.defaults();
      expect(s.ambientSound, isNull);
      expect(s.ambientVolume, kAmbientDefaultVolume);
      expect(s.ambientCustomFile, isNull);
      expect(s.ambientCustomName, isNull);
    });

    test('round-trip through JSON', () {
      final s = UserSettings.defaults().copyWith(
        ambientSound: kAmbientCustomId,
        ambientVolume: 0.25,
        ambientCustomFile: 'custom_1.mp3',
        ambientCustomName: 'My song',
      );
      final back = UserSettings.fromJson(s.toJson());
      expect(back.ambientSound, kAmbientCustomId);
      expect(back.ambientVolume, 0.25);
      expect(back.ambientCustomFile, 'custom_1.mp3');
      expect(back.ambientCustomName, 'My song');
    });

    test('settings saved before this feature load with the defaults', () {
      final json = UserSettings.defaults().toJson()
        ..remove('ambientSound')
        ..remove('ambientVolume')
        ..remove('ambientCustomFile')
        ..remove('ambientCustomName');
      final s = UserSettings.fromJson(json);
      expect(s.ambientSound, isNull);
      expect(s.ambientVolume, kAmbientDefaultVolume);
    });

    test('"off" is not written at all', () {
      final json = UserSettings.defaults().toJson();
      expect(json.containsKey('ambientSound'), isFalse);
      expect(json.containsKey('ambientCustomFile'), isFalse);
    });

    test('garbage in a backup is repaired, not trusted', () {
      final json = UserSettings.defaults().toJson()
        ..['ambientVolume'] = 'loud'
        ..['ambientSound'] = 5
        ..['ambientCustomFile'] = '   '
        ..['ambientCustomName'] = 42;
      final s = UserSettings.fromJson(json);
      expect(s.ambientVolume, kAmbientDefaultVolume);
      expect(s.ambientSound, isNull);
      expect(s.ambientCustomFile, isNull);
      expect(s.ambientCustomName, isNull);
    });

    test('copyWith can switch the sound off and keeps it otherwise', () {
      final on = UserSettings.defaults().copyWith(ambientSound: 'rain');
      expect(on.copyWith(ambientVolume: 0.9).ambientSound, 'rain');
      expect(on.copyWith(ambientSound: null).ambientSound, isNull);
    });
  });

  group('saved songs (the library)', () {
    const a = AmbientTrack(fileName: 'custom_1.mp3', title: 'First', bytes: 1200);
    const b = AmbientTrack(fileName: 'custom_2.m4a', title: 'Second', startMs: 120000);

    test('default to an empty list that is not written', () {
      final s = UserSettings.defaults();
      expect(s.ambientLibrary, isEmpty);
      expect(s.toJson().containsKey('ambientLibrary'), isFalse);
    });

    test('round-trip through JSON keeps titles, start points and sizes', () {
      final s = UserSettings.defaults().copyWith(
        ambientSound: kAmbientCustomId,
        ambientCustomFile: 'custom_2.m4a',
        ambientCustomName: 'Second',
        ambientLibrary: [a, b],
      );
      final back = UserSettings.fromJson(s.toJson());
      expect(back.ambientLibrary.map((t) => t.fileName), ['custom_1.mp3', 'custom_2.m4a']);
      expect(back.ambientLibrary[0].title, 'First');
      expect(back.ambientLibrary[0].bytes, 1200);
      expect(back.ambientLibrary[0].startMs, 0);
      expect(back.ambientLibrary[1].start, const Duration(minutes: 2));
    });

    test('the one song an older version saved becomes the first entry', () {
      final json = UserSettings.defaults().toJson()
        ..['ambientSound'] = kAmbientCustomId
        ..['ambientCustomFile'] = 'custom_7.mp3'
        ..['ambientCustomName'] = 'Old song';
      final s = UserSettings.fromJson(json);
      expect(s.ambientLibrary, hasLength(1));
      expect(s.ambientLibrary.single.fileName, 'custom_7.mp3');
      expect(s.ambientLibrary.single.title, 'Old song');
    });

    test('that song is not listed twice once the library knows it', () {
      final s = UserSettings.defaults().copyWith(
        ambientCustomFile: 'custom_1.mp3',
        ambientCustomName: 'First',
        ambientLibrary: [a],
      );
      expect(UserSettings.fromJson(s.toJson()).ambientLibrary, hasLength(1));
    });

    test('garbage entries are dropped, good ones kept, duplicates merged', () {
      final json = UserSettings.defaults().toJson()
        ..['ambientLibrary'] = [
          'nope',
          42,
          {'title': 'no file name'},
          {'fileName': '../../etc/passwd', 'title': 'escape'},
          {'fileName': r'..\\up.mp3', 'title': 'escape'},
          {'fileName': 'ok.mp3', 'title': '  ', 'startMs': -5, 'bytes': 'big'},
          {'fileName': 'ok.mp3', 'title': 'duplicate'},
        ];
      final s = UserSettings.fromJson(json);
      expect(s.ambientLibrary, hasLength(1));
      expect(s.ambientLibrary.single.fileName, 'ok.mp3');
      expect(s.ambientLibrary.single.title, 'ok.mp3');
      expect(s.ambientLibrary.single.startMs, 0);
      expect(s.ambientLibrary.single.bytes, 0);
    });

    test('a library longer than the limit is cut', () {
      final json = UserSettings.defaults().toJson()
        ..['ambientLibrary'] = [
          for (var i = 0; i < kAmbientMaxTracks + 5; i++)
            {'fileName': 'custom_$i.mp3', 'title': 'Song $i'},
        ];
      expect(UserSettings.fromJson(json).ambientLibrary, hasLength(kAmbientMaxTracks));
    });

    test('copyWith keeps the library unless told otherwise', () {
      final s = UserSettings.defaults().copyWith(ambientLibrary: [a]);
      expect(s.copyWith(ambientVolume: 0.2).ambientLibrary, [a]);
      expect(s.copyWith(ambientLibrary: const []).ambientLibrary, isEmpty);
    });

    test('a track can change its title and start point without losing its size', () {
      final moved = a.copyWith(startMs: 5000);
      expect(moved.startMs, 5000);
      expect(moved.bytes, 1200);
      expect(moved.fileName, a.fileName);
    });

    test('the selection starts the song at its saved start point', () {
      final s = UserSettings.defaults().copyWith(
        ambientSound: kAmbientCustomId,
        ambientCustomFile: 'custom_2.m4a',
        ambientLibrary: [a, b],
      );
      expect(AmbientSelection.fromSettings(s).customStart, const Duration(minutes: 2));
      expect(
        AmbientSelection.fromSettings(s.copyWith(ambientCustomFile: 'custom_1.mp3'))
            .customStart,
        Duration.zero,
      );
      // Volume changes keep the start point.
      expect(
        AmbientSelection.fromSettings(s).withVolume(0.9).customStart,
        const Duration(minutes: 2),
      );
    });
  });

  group('song time helpers', () {
    test('formatAmbientTime', () {
      expect(formatAmbientTime(Duration.zero), '0:00');
      expect(formatAmbientTime(const Duration(seconds: 5)), '0:05');
      expect(formatAmbientTime(const Duration(minutes: 2)), '2:00');
      expect(formatAmbientTime(const Duration(minutes: 12, seconds: 9)), '12:09');
      expect(formatAmbientTime(const Duration(hours: 1, minutes: 2, seconds: 5)), '1:02:05');
      expect(formatAmbientTime(const Duration(seconds: -4)), '0:00');
    });

    test('a song cannot start in its last few seconds', () {
      expect(maxAmbientStart(const Duration(minutes: 4)),
          const Duration(minutes: 3, seconds: 55));
      expect(maxAmbientStart(const Duration(seconds: 3)), Duration.zero);
      expect(maxAmbientStart(Duration.zero), Duration.zero);
    });
  });

  group('parseAmbientTime', () {
    test('a bare number is minutes', () {
      expect(parseAmbientTime('5'), const Duration(minutes: 5));
      expect(parseAmbientTime('90'), const Duration(minutes: 90));
    });

    test('m:ss and h:mm:ss', () {
      expect(parseAmbientTime('5:00'), const Duration(minutes: 5));
      expect(parseAmbientTime('2:30'), const Duration(minutes: 2, seconds: 30));
      expect(parseAmbientTime('0:45'), const Duration(seconds: 45));
      expect(parseAmbientTime('1:02:03'),
          const Duration(hours: 1, minutes: 2, seconds: 3));
    });

    test('spaces, Arabic digits and the full-width colon are fine', () {
      expect(parseAmbientTime(' 2 : 30 '), const Duration(minutes: 2, seconds: 30));
      expect(parseAmbientTime('٢:٣٠'), const Duration(minutes: 2, seconds: 30));
      expect(parseAmbientTime('۵'), const Duration(minutes: 5));
      expect(parseAmbientTime('2：30'), const Duration(minutes: 2, seconds: 30));
    });

    test('anything else is not a time', () {
      for (final bad in ['', ' ', 'abc', '-1', '1.5', ':30', '2:', '2:75', '1:75:00', '1:2:3:4', '12345']) {
        expect(parseAmbientTime(bad), isNull, reason: '"$bad"');
      }
    });
  });

  group('clampAmbientVolume', () {
    test('keeps 0..1, repairs the rest', () {
      expect(clampAmbientVolume(0.4), 0.4);
      expect(clampAmbientVolume(7), 1.0);
      expect(clampAmbientVolume(-3), 0.0);
      expect(clampAmbientVolume(double.nan), kAmbientDefaultVolume);
      expect(clampAmbientVolume(null), kAmbientDefaultVolume);
      expect(clampAmbientVolume('x'), kAmbientDefaultVolume);
    });
  });

  group('AmbientSound', () {
    test('ids are frozen: they live in saved settings and backups', () {
      expect(
        AmbientSound.values.map((s) => s.id).toList(),
        ['rain', 'waves', 'fire', 'white', 'pink', 'brown'],
      );
    });

    test('fromId finds every sound and ignores unknown ids', () {
      for (final s in AmbientSound.values) {
        expect(AmbientSound.fromId(s.id), s);
      }
      expect(AmbientSound.fromId('cafe'), isNull);
      expect(AmbientSound.fromId(kAmbientCustomId), isNull);
      expect(AmbientSound.fromId(null), isNull);
    });

    test('every asset lives in assets/sounds as .ogg', () {
      for (final s in AmbientSound.values) {
        expect(s.asset, startsWith('assets/sounds/'));
        expect(s.asset, endsWith('.ogg'));
      }
    });
  });

  group('AmbientSelection.fromSettings', () {
    UserSettings base() => UserSettings.defaults();

    test('off by default', () {
      expect(AmbientSelection.fromSettings(base()).isNone, isTrue);
    });

    test('a built-in sound', () {
      final sel = AmbientSelection.fromSettings(
          base().copyWith(ambientSound: 'fire', ambientVolume: 0.3));
      expect(sel.sound, AmbientSound.fire);
      expect(sel.isCustom, isFalse);
      expect(sel.volume, 0.3);
    });

    test('the user\'s own song', () {
      final sel = AmbientSelection.fromSettings(base().copyWith(
        ambientSound: kAmbientCustomId,
        ambientCustomFile: 'custom_9.m4a',
      ));
      expect(sel.isCustom, isTrue);
      expect(sel.customFile, 'custom_9.m4a');
      expect(sel.sound, isNull);
    });

    test('"custom" without a stored file means nothing to play', () {
      final sel = AmbientSelection.fromSettings(
          base().copyWith(ambientSound: kAmbientCustomId));
      expect(sel.isNone, isTrue);
    });

    test('an unknown id (backup from a newer version) means nothing', () {
      final sel =
          AmbientSelection.fromSettings(base().copyWith(ambientSound: 'cafe'));
      expect(sel.isNone, isTrue);
    });

    test('the key ignores the volume but not the sound', () {
      const a = AmbientSelection(sound: AmbientSound.rain, volume: 0.2);
      expect(a.withVolume(0.9).key, a.key);
      expect(const AmbientSelection(sound: AmbientSound.fire).key, isNot(a.key));
      expect(const AmbientSelection().key, isNull);
    });
  });

  group('ambientGain', () {
    test('is silent at 0, full at 1 and rises with the slider', () {
      expect(ambientGain(0), 0);
      expect(ambientGain(1), 1);
      expect(ambientGain(0.5), closeTo(0.25, 1e-9));
      var last = -1.0;
      for (var i = 0; i <= 20; i++) {
        final g = ambientGain(i / 20);
        expect(g, greaterThan(last));
        last = g;
      }
    });

    test('bad input falls back to the default level', () {
      expect(ambientGain(double.nan),
          closeTo(kAmbientDefaultVolume * kAmbientDefaultVolume, 1e-9));
    });
  });

  group('song file helpers', () {
    test('supported formats, any case', () {
      for (final name in [
        'a.mp3', 'a.MP3', 'b.m4a', 'c.aac', 'd.wav', 'e.ogg', 'f.opus', 'g.flac',
        'My song (live).Mp3',
      ]) {
        expect(isSupportedAmbientFile(name), isTrue, reason: name);
      }
    });

    test('unsupported or missing extensions are rejected', () {
      for (final name in ['a.wma', 'a.amr', 'a.mid', 'a.txt', 'song', 'mp3', '.mp3']) {
        expect(isSupportedAmbientFile(name), isFalse, reason: name);
      }
    });

    test('title drops the folder and the extension', () {
      expect(ambientTitleFromFileName('Rain on the roof.mp3'), 'Rain on the roof');
      expect(ambientTitleFromFileName('a.b.flac'), 'a.b');
    });
  });
}
