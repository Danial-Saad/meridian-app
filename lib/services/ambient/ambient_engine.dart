/// Where a sound comes from.
enum AmbientSourceKind { asset, file }

/// What the engine should play: a bundled loop or a file in the app's storage.
class AmbientSource {
  const AmbientSource.asset(this.location) : kind = AmbientSourceKind.asset;
  const AmbientSource.file(this.location) : kind = AmbientSourceKind.file;

  final AmbientSourceKind kind;
  final String location;

  bool get isFile => kind == AmbientSourceKind.file;

  /// Stable identity used to tell "same sound, new volume" from "new sound".
  String get key => '${kind.name}:$location';
}

enum AmbientPlayResult {
  ok,

  /// The audio engine could not start on this device.
  unavailable,

  /// The file is missing, corrupt or in a format the engine cannot decode.
  sourceFailed,

  /// Another app (a call, say) holds audio focus right now.
  focusDenied,
}

/// Things the system can do to our audio. Mapped from audio_session by the
/// real engine, triggered by hand in tests.
enum AmbientInterruption {
  /// Another app wants us quieter (navigation prompt).
  duck,
  unduck,

  /// Temporarily stop (phone call). A matching [resume] follows.
  pause,
  resume,

  /// Stop until the next focus session: another app took audio focus for good,
  /// or headphones were unplugged.
  stop,
}

/// Why the sound could not play. Shown to the user.
enum AmbientProblem { unavailable, fileMissing, fileUnreadable }

/// Plays one looping sound at a time. Everything above this interface is plain
/// Dart and is tested with a fake; [SoloudAmbientEngine] is the real one.
abstract class AmbientEngine {
  /// Set by the controller; the engine calls it for system audio events.
  void Function(AmbientInterruption event)? onInterruption;

  /// True while a voice is actually playing (or fading in or out).
  bool get isActive;

  /// Starts [source] on a loop, fading in over [fadeIn]. A voice that is already
  /// playing fades out over [fadeOut] (cross-fade). It begins at [startAt] and
  /// every repeat returns to [startAt], not to the beginning of the file. When
  /// [endsIn] is given the
  /// engine also schedules a stop at that moment on its own clock, so the sound
  /// still ends on time if the app's Dart timers are throttled in the background.
  Future<AmbientPlayResult> play(
    AmbientSource source, {
    required double volume,
    required Duration fadeIn,
    required Duration fadeOut,
    Duration? endsIn,
    Duration startAt = Duration.zero,
  });

  /// (Re)schedules the safety stop for the voice that is playing now.
  void scheduleEnd(Duration endsIn);

  /// Where the voice that is playing now is, or null when nothing plays.
  Duration? get position => null;

  /// Moves the voice that is playing now to [to]. No-op when idle.
  void seek(Duration to) {}

  /// Changes where the voice that is playing now returns to when it repeats.
  /// Does not move the playhead. No-op when idle.
  void setStart(Duration start) {}

  /// Length of [source], or null when it cannot be read. Never disturbs the
  /// voice that is playing.
  Future<Duration?> durationOf(AmbientSource source) async => null;

  /// Linear amplitude 0..1 (already shaped by `ambientGain`).
  void setVolume(double volume);

  /// Fades the current voice out and stops it. Safe to call when idle.
  Future<void> stop({required Duration fadeOut});

  /// Frees decoded audio held for quick resume. Safe to call when idle.
  Future<void> release();

  Future<void> dispose();
}
