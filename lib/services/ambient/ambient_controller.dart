import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/ambient_sound.dart';
import 'ambient_engine.dart';

/// Resolves the stored file name of the user's song to an absolute path, or
/// null when the file is gone.
typedef CustomPathResolver = Future<String?> Function(String fileName);

/// How much quieter the sound gets while another app asks us to duck.
const double kAmbientDuckFactor = 0.25;

/// Decides *whether* and *what* to play; the [AmbientEngine] decides *how*.
///
/// The rule is one line: play when there is something selected, a focus
/// session is running (or the user is trying a sound in the sheet), and the
/// system has not interrupted us. Every input just updates a field and calls
/// [_schedule]; reconciling is serialised, so a burst of changes (a slider
/// drag, a quick pause/resume) can never leave two voices playing.
class AmbientController extends ChangeNotifier {
  AmbientController({
    required AmbientEngine engine,
    required CustomPathResolver resolveCustomPath,
    this.onProblem,
    this.fade = const Duration(milliseconds: 700),
  })  : _engine = engine,
        _resolveCustomPath = resolveCustomPath {
    _engine.onInterruption = _onInterruption;
  }

  final AmbientEngine _engine;
  final CustomPathResolver _resolveCustomPath;

  /// Called once each time a problem appears (not on every retry).
  final void Function(AmbientProblem problem)? onProblem;

  final Duration fade;

  AmbientSelection _selection = const AmbientSelection();
  bool _sessionRunning = false;
  DateTime? _endsAt;
  bool _previewing = false;
  bool _paused = false; // interruption that will end by itself
  bool _halted = false; // interruption that will not: wait for the next session
  bool _ducked = false;
  // The user pressed the sheet's pause button: stay quiet until they press play,
  // pick another sound, or the next focus session starts.
  bool _userStopped = false;

  String? _playingKey;
  Duration _playingStart = Duration.zero;
  AmbientProblem? _problem;

  bool _dirty = false;
  bool _draining = false;
  Future<void> _idle = Future<void>.value();
  bool _disposed = false;

  AmbientSelection get selection => _selection;
  bool get isPlaying => _playingKey != null;
  AmbientProblem? get problem => _problem;

  /// Where the sound that is playing now is (the song's playhead), or null.
  Duration? get position => _playingKey == null ? null : _engine.position;

  /// Length of the audio at [source], or null when it cannot be read.
  Future<Duration?> durationOf(AmbientSource source) async {
    try {
      return await _engine.durationOf(source);
    } catch (_) {
      return null;
    }
  }

  /// Moves the playhead. Does nothing while silent.
  void seekTo(Duration to) {
    if (_playingKey != null) _engine.seek(to);
  }

  /// The sheet's play / pause button. Pausing is remembered (even during a focus
  /// session) until the user plays again; playing outside a session previews.
  void togglePlayback() {
    if (isPlaying) {
      _userStopped = true;
    } else {
      _userStopped = false;
      _halted = false;
      if (!_sessionRunning) _previewing = true;
    }
    _schedule();
  }

  /// Completes when every queued change has been applied (for tests).
  Future<void> get idle => _idle;

  /// The sound and volume chosen in settings.
  void setSelection(AmbientSelection selection) {
    if (selection.key != _selection.key) {
      _halted = false;
      _userStopped = false;
      _problem = null;
    }
    _selection = selection;
    _schedule();
  }

  /// A focus session started, paused or ended. [endsAt] is when it is due to
  /// finish; it lets the engine stop the sound on time even in the background.
  void setSession({required bool running, DateTime? endsAt}) {
    final started = running && !_sessionRunning;
    _sessionRunning = running;
    _endsAt = running ? endsAt : null;
    if (started) {
      _halted = false;
      _userStopped = false;
      _problem = null;
    }
    _schedule();
  }

  /// True while the sound sheet is open and the user is trying sounds.
  void setPreviewing(bool previewing) {
    if (previewing) {
      _halted = false;
      _userStopped = false;
    }
    _previewing = previewing;
    _schedule();
  }

  void _onInterruption(AmbientInterruption event) {
    switch (event) {
      case AmbientInterruption.duck:
        _ducked = true;
      case AmbientInterruption.unduck:
        _ducked = false;
      case AmbientInterruption.pause:
        _paused = true;
      case AmbientInterruption.resume:
        _paused = false;
      case AmbientInterruption.stop:
        _halted = true;
    }
    _schedule();
  }

  void _schedule() {
    if (_disposed) return;
    _dirty = true;
    if (_draining) return;
    _draining = true;
    _idle = _drain();
  }

  Future<void> _drain() async {
    try {
      while (_dirty && !_disposed) {
        _dirty = false;
        try {
          await _reconcile();
        } catch (e) {
          debugPrint('Ambient: $e');
        }
      }
    } finally {
      _draining = false;
    }
  }

  Future<void> _reconcile() async {
    final sel = _selection;
    final endsIn = (_sessionRunning && _endsAt != null)
        ? _endsAt!.difference(DateTime.now())
        : null;
    final wanted = !sel.isNone &&
        (_sessionRunning || _previewing) &&
        !_paused &&
        !_halted &&
        !_userStopped &&
        (endsIn == null || endsIn > Duration.zero);

    if (!wanted) {
      await _stopIfPlaying();
      if (sel.isNone) await _engine.release();
      return;
    }

    final source = await _sourceFor(sel);
    if (source == null) {
      _raise(AmbientProblem.fileMissing);
      await _stopIfPlaying();
      return;
    }

    final gain = ambientGain(sel.volume) * (_ducked ? kAmbientDuckFactor : 1.0);
    final start = sel.isCustom ? sel.customStart : Duration.zero;

    // Same sound already playing: only the volume, the end time and the point
    // it repeats from change.
    if (_playingKey == source.key && _engine.isActive) {
      _engine.setVolume(gain);
      if (endsIn != null) _engine.scheduleEnd(endsIn);
      if (_playingStart != start) {
        _playingStart = start;
        _engine.setStart(start);
      }
      return;
    }

    final result = await _engine.play(
      source,
      volume: gain,
      fadeIn: fade,
      fadeOut: fade,
      endsIn: endsIn,
      startAt: start,
    );
    switch (result) {
      case AmbientPlayResult.ok:
        _playingKey = source.key;
        _playingStart = start;
        _problem = null;
        _notify();
      case AmbientPlayResult.unavailable:
        _playingKey = null;
        _raise(AmbientProblem.unavailable);
      case AmbientPlayResult.sourceFailed:
        _playingKey = null;
        _raise(sel.isCustom
            ? AmbientProblem.fileUnreadable
            : AmbientProblem.unavailable);
      case AmbientPlayResult.focusDenied:
        // A call (or similar) is using the speaker: stay quiet, no error.
        _playingKey = null;
        _notify();
    }
  }

  Future<AmbientSource?> _sourceFor(AmbientSelection sel) async {
    final builtIn = sel.sound;
    if (builtIn != null) return AmbientSource.asset(builtIn.asset);
    final file = sel.customFile;
    if (file == null) return null;
    final path = await _resolveCustomPath(file);
    return path == null ? null : AmbientSource.file(path);
  }

  Future<void> _stopIfPlaying() async {
    if (_playingKey == null && !_engine.isActive) return;
    await _engine.stop(fadeOut: fade);
    _playingKey = null;
    _notify();
  }

  void _raise(AmbientProblem problem) {
    if (_problem == problem) return;
    _problem = problem;
    _notify();
    onProblem?.call(problem);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _engine.onInterruption = null;
    // Fire and forget: nothing waits for the audio engine at teardown.
    unawaited(
      _engine
          .stop(fadeOut: Duration.zero)
          .then((_) => _engine.dispose())
          .catchError((Object _) {}),
    );
    super.dispose();
  }
}
