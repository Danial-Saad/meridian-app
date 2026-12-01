import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/models/ambient_sound.dart';
import 'package:meridian/services/ambient/ambient_controller.dart';
import 'package:meridian/services/ambient/ambient_engine.dart';

/// Records what the controller asks of the audio engine.
class FakeEngine extends AmbientEngine {
  AmbientPlayResult nextResult = AmbientPlayResult.ok;
  bool active = false;
  bool disposed = false;
  int playCount = 0;
  int scheduleEndCount = 0;
  int releaseCount = 0;
  AmbientSource? lastSource;
  double? lastVolume;
  Duration? lastEndsIn;
  Duration? lastStartAt;
  Duration? fakePosition;
  Duration? lastSeek;
  Duration? lastSetStart;
  Duration? songLength;
  final List<String> calls = [];

  @override
  bool get isActive => active;

  @override
  Future<AmbientPlayResult> play(
    AmbientSource source, {
    required double volume,
    required Duration fadeIn,
    required Duration fadeOut,
    Duration? endsIn,
    Duration startAt = Duration.zero,
  }) async {
    calls.add('play');
    playCount++;
    lastSource = source;
    lastStartAt = startAt;
    lastVolume = volume;
    lastEndsIn = endsIn;
    if (nextResult == AmbientPlayResult.ok) active = true;
    return nextResult;
  }

  @override
  void scheduleEnd(Duration endsIn) {
    scheduleEndCount++;
    lastEndsIn = endsIn;
  }

  @override
  Duration? get position => active ? fakePosition : null;

  @override
  void seek(Duration to) {
    calls.add('seek');
    lastSeek = to;
  }

  @override
  void setStart(Duration start) {
    calls.add('setStart');
    lastSetStart = start;
  }

  @override
  Future<Duration?> durationOf(AmbientSource source) async => songLength;

  @override
  void setVolume(double volume) {
    calls.add('volume');
    lastVolume = volume;
  }

  @override
  Future<void> stop({required Duration fadeOut}) async {
    calls.add('stop');
    active = false;
  }

  @override
  Future<void> release() async {
    calls.add('release');
    releaseCount++;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

const rain = AmbientSelection(sound: AmbientSound.rain);
const fire = AmbientSelection(sound: AmbientSound.fire);
const song = AmbientSelection(customFile: 'custom_1.mp3');

DateTime inMinutes(int m) => DateTime.now().add(Duration(minutes: m));

void main() {
  late FakeEngine engine;
  late List<AmbientProblem> problems;
  late String? resolvedPath;
  late AmbientController controller;

  setUp(() {
    engine = FakeEngine();
    problems = [];
    resolvedPath = '/data/ambient/custom_1.mp3';
    controller = AmbientController(
      engine: engine,
      resolveCustomPath: (_) async => resolvedPath,
      onProblem: problems.add,
    );
  });

  tearDown(() => controller.dispose());

  Future<void> startSession({int minutes = 25}) async {
    controller.setSession(running: true, endsAt: inMinutes(minutes));
    await controller.idle;
  }

  test('stays silent until a focus session runs', () async {
    controller.setSelection(rain);
    await controller.idle;
    expect(engine.playCount, 0);
    expect(controller.isPlaying, isFalse);
  });

  test('plays the chosen sound for the session and passes the end time', () async {
    controller.setSelection(rain);
    await startSession();
    expect(engine.playCount, 1);
    expect(engine.lastSource!.key, 'asset:assets/sounds/rain.ogg');
    expect(controller.isPlaying, isTrue);
    expect(engine.lastEndsIn!, greaterThan(const Duration(minutes: 24, seconds: 50)));
    expect(engine.lastEndsIn!, lessThanOrEqualTo(const Duration(minutes: 25)));
  });

  test('nothing selected means nothing plays, even in a session', () async {
    controller.setSelection(const AmbientSelection());
    await startSession();
    expect(engine.playCount, 0);
  });

  test('pause stops the sound and resume plays it again', () async {
    controller.setSelection(rain);
    await startSession();
    controller.setSession(running: false);
    await controller.idle;
    expect(engine.active, isFalse);
    expect(controller.isPlaying, isFalse);

    await startSession();
    expect(engine.playCount, 2);
    expect(controller.isPlaying, isTrue);
  });

  test('moving the slider changes the volume without restarting', () async {
    controller.setSelection(rain);
    await startSession();
    controller.setSelection(rain.withVolume(0.3));
    await controller.idle;
    expect(engine.playCount, 1);
    expect(engine.lastVolume, closeTo(ambientGain(0.3), 1e-9));
  });

  test('picking another sound mid-session switches to it', () async {
    controller.setSelection(rain);
    await startSession();
    controller.setSelection(fire);
    await controller.idle;
    expect(engine.playCount, 2);
    expect(engine.lastSource!.key, 'asset:assets/sounds/fire.ogg');
  });

  test('choosing "off" stops it and frees the audio', () async {
    controller.setSelection(rain);
    await startSession();
    controller.setSelection(const AmbientSelection());
    await controller.idle;
    expect(engine.active, isFalse);
    expect(engine.releaseCount, greaterThan(0));
  });

  group('preview while the sheet is open', () {
    test('plays outside a session and stops when the sheet closes', () async {
      controller.setSelection(rain);
      controller.setPreviewing(true);
      await controller.idle;
      expect(controller.isPlaying, isTrue);
      expect(engine.lastEndsIn, isNull);

      controller.setPreviewing(false);
      await controller.idle;
      expect(controller.isPlaying, isFalse);
    });

    test('a session starting mid-preview keeps the same voice', () async {
      controller.setSelection(rain);
      controller.setPreviewing(true);
      await controller.idle;
      await startSession();
      expect(engine.playCount, 1);
      expect(engine.scheduleEndCount, greaterThan(0));

      controller.setPreviewing(false);
      await controller.idle;
      expect(controller.isPlaying, isTrue);
    });
  });

  test('a session whose end time already passed never starts the sound', () async {
    controller.setSelection(rain);
    controller.setSession(
        running: true, endsAt: DateTime.now().subtract(const Duration(seconds: 1)));
    await controller.idle;
    expect(engine.playCount, 0);
  });

  group('system interruptions', () {
    test('a call pauses the sound and it comes back afterwards', () async {
      controller.setSelection(rain);
      await startSession();
      engine.onInterruption!(AmbientInterruption.pause);
      await controller.idle;
      expect(controller.isPlaying, isFalse);

      engine.onInterruption!(AmbientInterruption.resume);
      await controller.idle;
      expect(controller.isPlaying, isTrue);
      expect(engine.playCount, 2);
    });

    test('another app taking over keeps it stopped until the next session', () async {
      controller.setSelection(rain);
      await startSession();
      engine.onInterruption!(AmbientInterruption.stop);
      await controller.idle;
      engine.onInterruption!(AmbientInterruption.resume);
      await controller.idle;
      expect(controller.isPlaying, isFalse);

      controller.setSession(running: false);
      await controller.idle;
      await startSession();
      expect(controller.isPlaying, isTrue);
    });

    test('ducking lowers the volume and unducking restores it', () async {
      controller.setSelection(rain);
      await startSession();
      final normal = ambientGain(rain.volume);

      engine.onInterruption!(AmbientInterruption.duck);
      await controller.idle;
      expect(engine.lastVolume, closeTo(normal * kAmbientDuckFactor, 1e-9));

      engine.onInterruption!(AmbientInterruption.unduck);
      await controller.idle;
      expect(engine.lastVolume, closeTo(normal, 1e-9));
      expect(engine.playCount, 1);
    });
  });

  group('problems', () {
    test('an engine that cannot start is reported once and never throws', () async {
      engine.nextResult = AmbientPlayResult.unavailable;
      controller.setSelection(rain);
      await startSession();
      controller.setSelection(rain.withVolume(0.5));
      await controller.idle;
      expect(problems, [AmbientProblem.unavailable]);
      expect(controller.problem, AmbientProblem.unavailable);
      expect(controller.isPlaying, isFalse);
    });

    test('a missing song is reported and nothing plays', () async {
      resolvedPath = null;
      controller.setSelection(song);
      await startSession();
      expect(problems, [AmbientProblem.fileMissing]);
      expect(engine.playCount, 0);
    });

    test('a song the engine cannot decode is reported as unreadable', () async {
      engine.nextResult = AmbientPlayResult.sourceFailed;
      controller.setSelection(song);
      await startSession();
      expect(problems, [AmbientProblem.fileUnreadable]);
    });

    test('a call holding the speaker keeps it quiet without an error', () async {
      engine.nextResult = AmbientPlayResult.focusDenied;
      controller.setSelection(rain);
      await startSession();
      expect(problems, isEmpty);
      expect(controller.isPlaying, isFalse);
    });

    test('the problem is raised again at the next session', () async {
      resolvedPath = null;
      controller.setSelection(song);
      await startSession();
      controller.setSession(running: false);
      await controller.idle;
      await startSession();
      expect(problems.length, 2);
    });
  });

  test('the user\'s own song plays from its resolved path', () async {
    controller.setSelection(song);
    await startSession();
    expect(engine.lastSource!.isFile, isTrue);
    expect(engine.lastSource!.location, '/data/ambient/custom_1.mp3');
  });

  group('the user\'s song: start point, pause button, position', () {
    const songFrom2 = AmbientSelection(
      customFile: 'custom_1.mp3',
      customStart: Duration(minutes: 2),
    );

    test('plays from the chosen start point', () async {
      controller.setSelection(songFrom2);
      await startSession();
      expect(engine.lastStartAt, const Duration(minutes: 2));
    });

    test('built-in sounds always start at zero', () async {
      controller.setSelection(rain);
      await startSession();
      expect(engine.lastStartAt, Duration.zero);
    });

    test('moving the start point while playing changes where it repeats from, '
        'without restarting', () async {
      controller.setSelection(song);
      await startSession();
      expect(engine.playCount, 1);

      controller.setSelection(songFrom2);
      await controller.idle;
      expect(engine.playCount, 1);
      expect(engine.lastSetStart, const Duration(minutes: 2));
    });

    test('an unchanged start point does not touch the engine', () async {
      controller.setSelection(songFrom2);
      await startSession();
      controller.setSelection(songFrom2.withVolume(0.9));
      await controller.idle;
      expect(engine.calls.contains('setStart'), isFalse);
    });

    test('the pause button stops the song, even during a session, until play',
        () async {
      controller.setSelection(songFrom2);
      await startSession();
      expect(controller.isPlaying, isTrue);

      controller.togglePlayback();
      await controller.idle;
      expect(controller.isPlaying, isFalse);

      // Volume changes and re-selecting the same song do not wake it up.
      controller.setSelection(songFrom2.withVolume(0.8));
      await controller.idle;
      expect(controller.isPlaying, isFalse);

      controller.togglePlayback();
      await controller.idle;
      expect(controller.isPlaying, isTrue);
      expect(engine.lastStartAt, const Duration(minutes: 2));
    });

    test('play outside a session previews, and closing the sheet stops it',
        () async {
      controller.setSelection(songFrom2);
      controller.togglePlayback();
      await controller.idle;
      expect(controller.isPlaying, isTrue);

      controller.setPreviewing(false);
      await controller.idle;
      expect(controller.isPlaying, isFalse);
    });

    test('picking another sound or a new session lifts the pause', () async {
      controller.setSelection(songFrom2);
      await startSession();
      controller.togglePlayback();
      await controller.idle;
      expect(controller.isPlaying, isFalse);

      controller.setSelection(rain);
      await controller.idle;
      expect(controller.isPlaying, isTrue);

      controller.togglePlayback();
      await controller.idle;
      controller.setSession(running: false);
      await controller.idle;
      await startSession();
      expect(controller.isPlaying, isTrue);
    });

    test('position and seeking only exist while playing', () async {
      controller.setSelection(songFrom2);
      expect(controller.position, isNull);
      controller.seekTo(const Duration(seconds: 30));
      expect(engine.lastSeek, isNull);

      await startSession();
      engine.fakePosition = const Duration(minutes: 3);
      expect(controller.position, const Duration(minutes: 3));
      controller.seekTo(const Duration(minutes: 1));
      expect(engine.lastSeek, const Duration(minutes: 1));
    });

    test('the length of a song comes from the engine', () async {
      engine.songLength = const Duration(minutes: 4, seconds: 15);
      expect(
        await controller.durationOf(const AmbientSource.file('/x/custom_1.mp3')),
        const Duration(minutes: 4, seconds: 15),
      );
    });
  });

  test('disposing stops and disposes the engine', () async {
    controller.setSelection(rain);
    await startSession();
    controller.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(engine.disposed, isTrue);
    expect(engine.onInterruption, isNull);
  });
}
