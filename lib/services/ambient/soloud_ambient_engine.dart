import 'dart:async';
import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import 'ambient_engine.dart';

/// [AmbientEngine] on top of flutter_soloud (gapless looping, per-voice fades)
/// and audio_session (calls, other apps, unplugged headphones).
///
/// Nothing happens at app start: the audio device is opened the first time a
/// sound is played, and every failure is swallowed into
/// [AmbientPlayResult.unavailable], so audio problems can never break Focus.
class SoloudAmbientEngine extends AmbientEngine {
  SoloudAmbientEngine();

  // Looked up lazily so that merely creating the engine never touches native code.
  SoLoud get _soloud => SoLoud.instance;

  /// Extra time after the session end before the safety stop fires. The normal
  /// graceful fade-out (from the controller) replaces this stop; it only fires
  /// when Dart timers were throttled in the background.
  static const Duration _endGrace = Duration(milliseconds: 1200);

  /// Longest compressed file we will decode fully into memory as a fallback
  /// (m4a/aac cannot always be streamed from disk).
  static const int _maxDecodeFallbackBytes = 20 * 1024 * 1024;

  bool _sessionTried = false;
  AudioSession? _session;
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  AudioSource? _source;
  String? _sourceKey;
  SoundHandle? _handle;

  Timer? _deactivateTimer;
  final List<Timer> _disposeTimers = [];

  Future<bool> _ensureReady() async {
    try {
      if (!_soloud.isInitialized) await _soloud.init();
    } catch (e) {
      debugPrint('Ambient: audio engine failed to start: $e');
      return false;
    }
    await _configureSession();
    return true;
  }

  Future<void> _configureSession() async {
    if (_sessionTried) return;
    _sessionTried = true;
    // audio_session has no Windows/Linux implementation.
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
      _subscriptions.add(session.interruptionEventStream.listen(_onSystemEvent));
      _subscriptions.add(session.becomingNoisyEventStream
          .listen((_) => onInterruption?.call(AmbientInterruption.stop)));
      _session = session;
    } catch (e) {
      debugPrint('Ambient: audio session unavailable: $e');
    }
  }

  void _onSystemEvent(AudioInterruptionEvent event) {
    final AmbientInterruption mapped;
    if (event.begin) {
      mapped = event.type == AudioInterruptionType.duck
          ? AmbientInterruption.duck
          : AmbientInterruption.pause;
    } else {
      mapped = switch (event.type) {
        AudioInterruptionType.duck => AmbientInterruption.unduck,
        AudioInterruptionType.pause => AmbientInterruption.resume,
        // "Ended, but do not resume on your own" (another app took over).
        AudioInterruptionType.unknown => AmbientInterruption.stop,
      };
    }
    onInterruption?.call(mapped);
  }

  @override
  bool get isActive {
    final handle = _handle;
    if (handle == null) return false;
    try {
      return _soloud.getIsValidVoiceHandle(handle);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<AmbientPlayResult> play(
    AmbientSource source, {
    required double volume,
    required Duration fadeIn,
    required Duration fadeOut,
    Duration? endsIn,
    Duration startAt = Duration.zero,
  }) async {
    if (!await _ensureReady()) return AmbientPlayResult.unavailable;

    final session = _session;
    if (session != null) {
      try {
        // Asks other apps (music, video) to pause, like a media player would.
        if (!await session.setActive(true)) return AmbientPlayResult.focusDenied;
      } catch (_) {
        // Keep going: playing without focus is better than not playing.
      }
    }
    _deactivateTimer?.cancel();

    AudioSource loaded;
    try {
      loaded = await _load(source, fadeOut);
    } catch (e) {
      debugPrint('Ambient: could not load ${source.location}: $e');
      return AmbientPlayResult.sourceFailed;
    }

    try {
      final previous = _handle;
      _handle = null;
      if (previous != null) _fadeOutAndStop(previous, fadeOut);

      final handle = _soloud.play(
        loaded,
        volume: fadeIn > Duration.zero ? 0.0 : volume,
        looping: true,
        // Every repeat jumps back here instead of to the start of the file.
        loopingStartAt: startAt,
      );
      // The first pass also begins at the chosen point (it is silent and fading
      // in, so the jump is not heard).
      if (startAt > Duration.zero) {
        try {
          _soloud.seek(handle, startAt);
        } catch (e) {
          debugPrint('Ambient: could not seek to the start point: $e');
        }
      }
      if (fadeIn > Duration.zero) _soloud.fadeVolume(handle, volume, fadeIn);
      _handle = handle;
      if (endsIn != null) scheduleEnd(endsIn);
      return AmbientPlayResult.ok;
    } catch (e) {
      // The cached source may have been disposed under us: forget it so the
      // next attempt loads it again.
      debugPrint('Ambient: playback failed: $e');
      _source = null;
      _sourceKey = null;
      return AmbientPlayResult.sourceFailed;
    }
  }

  Future<AudioSource> _load(AmbientSource source, Duration fadeOut) async {
    final cached = _source;
    if (cached != null && _sourceKey == source.key) return cached;

    final AudioSource loaded;
    if (source.isFile) {
      loaded = await _loadFile(source.location);
    } else {
      loaded = await _soloud.loadAsset(source.location);
    }
    // Switching sounds: the old one is freed once its voice has faded out.
    _retire(cached, fadeOut + const Duration(milliseconds: 400));
    _source = loaded;
    _sourceKey = source.key;
    return loaded;
  }

  Future<AudioSource> _loadFile(String path) async {
    try {
      // Streams from disk: a 5-minute song does not have to fit in memory.
      return await _soloud.loadFile(path, mode: LoadMode.disk);
    } catch (e) {
      final size = await File(path).length();
      if (size > _maxDecodeFallbackBytes) rethrow;
      debugPrint('Ambient: streaming failed ($e), decoding to memory instead');
      return _soloud.loadFile(path, mode: LoadMode.memory);
    }
  }

  void _retire(AudioSource? source, Duration after) {
    if (source == null) return;
    late final Timer timer;
    timer = Timer(after, () {
      _disposeTimers.remove(timer);
      try {
        unawaited(_soloud.disposeSource(source).catchError((Object _) {}));
      } catch (_) {}
    });
    _disposeTimers.add(timer);
  }

  @override
  Duration? get position {
    final handle = _handle;
    if (handle == null) return null;
    try {
      return _soloud.getIsValidVoiceHandle(handle)
          ? _soloud.getPosition(handle)
          : null;
    } catch (_) {
      return null;
    }
  }

  @override
  void seek(Duration to) {
    final handle = _handle;
    if (handle == null) return;
    try {
      if (_soloud.getIsValidVoiceHandle(handle)) _soloud.seek(handle, to);
    } catch (e) {
      debugPrint('Ambient: seek failed: $e');
    }
  }

  @override
  void setStart(Duration start) {
    final handle = _handle;
    if (handle == null) return;
    try {
      if (_soloud.getIsValidVoiceHandle(handle)) {
        _soloud.setLoopPoint(handle, start);
      }
    } catch (e) {
      debugPrint('Ambient: could not change the start point: $e');
    }
  }

  @override
  Future<Duration?> durationOf(AmbientSource source) async {
    if (!await _ensureReady()) return null;
    try {
      // The sound that is already loaded: just ask it.
      final cached = _source;
      if (cached != null && _sourceKey == source.key) {
        final d = _soloud.getLength(cached);
        return d > Duration.zero ? d : null;
      }
      // Otherwise load it on the side and drop it again, so the voice that is
      // playing (and its cached source) are never touched.
      final AudioSource temp = source.isFile
          ? await _loadFile(source.location)
          : await _soloud.loadAsset(source.location);
      try {
        final d = _soloud.getLength(temp);
        return d > Duration.zero ? d : null;
      } finally {
        try {
          await _soloud.disposeSource(temp);
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('Ambient: could not read the length of ${source.location}: $e');
      return null;
    }
  }

  @override
  void scheduleEnd(Duration endsIn) {
    final handle = _handle;
    if (handle == null) return;
    try {
      if (_soloud.getIsValidVoiceHandle(handle)) {
        _soloud.scheduleStop(handle, endsIn + _endGrace);
      }
    } catch (_) {}
  }

  @override
  void setVolume(double volume) {
    final handle = _handle;
    if (handle == null) return;
    try {
      // A short fade (not setVolume): it also replaces a fade-in still running,
      // which would otherwise overwrite the new level when it finishes.
      if (_soloud.getIsValidVoiceHandle(handle)) {
        _soloud.fadeVolume(handle, volume, const Duration(milliseconds: 80));
      }
    } catch (_) {}
  }

  @override
  Future<void> stop({required Duration fadeOut}) async {
    final handle = _handle;
    _handle = null;
    if (handle != null) _fadeOutAndStop(handle, fadeOut);

    // Give audio focus back once nothing is playing, so a music app can resume.
    _deactivateTimer?.cancel();
    final session = _session;
    if (session != null) {
      _deactivateTimer = Timer(fadeOut + const Duration(milliseconds: 300), () {
        if (_handle == null) {
          unawaited(session.setActive(false).catchError((Object _) => false));
        }
      });
    }
  }

  void _fadeOutAndStop(SoundHandle handle, Duration fadeOut) {
    try {
      if (!_soloud.getIsValidVoiceHandle(handle)) return;
      if (fadeOut <= Duration.zero) {
        unawaited(_soloud.stop(handle).catchError((Object _) {}));
        return;
      }
      _soloud.fadeVolume(handle, 0.0, fadeOut);
      // Replaces any earlier safety stop for this voice.
      _soloud.scheduleStop(handle, fadeOut);
    } catch (e) {
      debugPrint('Ambient: stop failed: $e');
    }
  }

  @override
  Future<void> release() async {
    final source = _source;
    _source = null;
    _sourceKey = null;
    _retire(source, const Duration(milliseconds: 1500));
  }

  @override
  Future<void> dispose() async {
    for (final t in _disposeTimers) {
      t.cancel();
    }
    _disposeTimers.clear();
    _deactivateTimer?.cancel();
    for (final s in _subscriptions) {
      await s.cancel();
    }
    _subscriptions.clear();
    _handle = null;
    _source = null;
    _sourceKey = null;
    try {
      if (_soloud.isInitialized) _soloud.deinit();
    } catch (_) {}
  }
}
