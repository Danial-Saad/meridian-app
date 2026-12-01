import 'package:path/path.dart' as p;

import 'domain.dart';

/// Value stored in [UserSettings.ambientSound] when the user's own song is chosen.
const String kAmbientCustomId = 'custom';

/// Looping sounds bundled with the app (assets/sounds/, made by
/// tools/ambient_sounds.py). [id] is persisted in settings and in backups:
/// never rename an id, only add new ones.
///
/// To add a sound: drop `<name>.ogg` into assets/sounds/, add an entry here and
/// a label key to the three ARB files (and to `ambientLabel` in ambient_sheet).
enum AmbientSound {
  rain('rain', 'assets/sounds/rain.ogg'),
  waves('waves', 'assets/sounds/waves.ogg'),
  fire('fire', 'assets/sounds/fire.ogg'),
  whiteNoise('white', 'assets/sounds/white_noise.ogg'),
  pinkNoise('pink', 'assets/sounds/pink_noise.ogg'),
  brownNoise('brown', 'assets/sounds/brown_noise.ogg');

  const AmbientSound(this.id, this.asset);

  final String id;
  final String asset;

  /// Unknown or missing ids (a backup from a newer version, say) give null.
  static AmbientSound? fromId(String? id) {
    if (id == null) return null;
    for (final s in values) {
      if (s.id == id) return s;
    }
    return null;
  }
}

/// What the Focus screen should be playing: nothing, one built-in sound, or one
/// of the user's own songs (from where it should start), plus the slider position.
class AmbientSelection {
  const AmbientSelection({
    this.sound,
    this.customFile,
    this.customStart = Duration.zero,
    this.volume = kAmbientDefaultVolume,
  }) : assert(sound == null || customFile == null);

  /// Built-in sound, or null.
  final AmbientSound? sound;

  /// File name (inside the app's ambient folder) of the user's song, or null.
  final String? customFile;

  /// Where the user's song starts (and returns to when it repeats). Zero for
  /// built-in sounds.
  final Duration customStart;

  /// Slider position 0..1. Use [ambientGain] for the actual amplitude.
  final double volume;

  bool get isNone => sound == null && customFile == null;
  bool get isCustom => customFile != null;

  /// Identity of the sound itself (ignores the volume).
  String? get key => sound != null
      ? 'asset:${sound!.id}'
      : (customFile != null ? 'file:$customFile' : null);

  AmbientSelection withVolume(double v) => AmbientSelection(
        sound: sound,
        customFile: customFile,
        customStart: customStart,
        volume: clampAmbientVolume(v),
      );

  factory AmbientSelection.fromSettings(UserSettings s) {
    final volume = clampAmbientVolume(s.ambientVolume);
    if (s.ambientSound == kAmbientCustomId) {
      final file = s.ambientCustomFile;
      // 'custom' without a stored file means nothing to play.
      if (file == null || file.isEmpty) return AmbientSelection(volume: volume);
      var start = Duration.zero;
      for (final track in s.ambientLibrary) {
        if (track.fileName == file) {
          start = track.start;
          break;
        }
      }
      return AmbientSelection(
        customFile: file,
        customStart: start,
        volume: volume,
      );
    }
    return AmbientSelection(
      sound: AmbientSound.fromId(s.ambientSound),
      volume: volume,
    );
  }
}

/// Slider position -> amplitude. Loudness is perceived roughly logarithmically,
/// so a squared curve gives the slider a usable range at the quiet end.
double ambientGain(double volume) {
  final v = clampAmbientVolume(volume);
  return v * v;
}

/// Formats the engine can decode on Android and Windows (see the README).
const Set<String> kAmbientAudioExtensions = {
  'mp3',
  'm4a',
  'aac',
  'wav',
  'ogg',
  'oga',
  'opus',
  'flac',
};

bool isSupportedAmbientFile(String fileName) {
  final ext = p.extension(fileName).toLowerCase();
  if (ext.length < 2) return false;
  return kAmbientAudioExtensions.contains(ext.substring(1));
}

/// "Rain on the roof.mp3" -> "Rain on the roof"
String ambientTitleFromFileName(String fileName) {
  final base = p.basenameWithoutExtension(fileName).trim();
  return base.isEmpty ? fileName : base;
}

/// A song cannot start closer to its end than this, or the repeat would be a
/// stutter instead of a loop.
const Duration kAmbientMinTail = Duration(seconds: 5);

/// The latest point a song of length [total] may start from.
Duration maxAmbientStart(Duration total) {
  final latest = total - kAmbientMinTail;
  return latest > Duration.zero ? latest : Duration.zero;
}

/// 125 s -> "2:05", 3725 s -> "1:02:05".
String formatAmbientTime(Duration d) {
  final total = d.inSeconds < 0 ? 0 : d.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  final ss = s.toString().padLeft(2, '0');
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$ss';
  return '$m:$ss';
}

/// Reads a time typed by the user: "5" is 5 minutes, "2:30" is 2 min 30 s,
/// "1:02:03" is 1 h 2 min 3 s. Eastern Arabic digits and the full-width colon
/// are accepted. Null when the text is not a time (empty parts, letters,
/// seconds or minutes of 60 or more after a colon...).
Duration? parseAmbientTime(String input) {
  final cleaned = StringBuffer();
  for (final rune in input.replaceAll('：', ':').runes) {
    if (rune >= 0x0660 && rune <= 0x0669) {
      cleaned.writeCharCode(0x30 + rune - 0x0660); // Arabic-Indic digits
    } else if (rune >= 0x06F0 && rune <= 0x06F9) {
      cleaned.writeCharCode(0x30 + rune - 0x06F0); // Persian digits
    } else if (!String.fromCharCode(rune).contains(RegExp(r'\s'))) {
      cleaned.writeCharCode(rune);
    }
  }
  final parts = cleaned.toString().split(':');
  if (parts.length > 3) return null;
  final numbers = <int>[];
  for (final part in parts) {
    if (part.isEmpty || part.length > 4 || !RegExp(r'^[0-9]+$').hasMatch(part)) {
      return null;
    }
    numbers.add(int.parse(part));
  }
  var hours = 0, minutes = 0, seconds = 0;
  switch (numbers.length) {
    case 1:
      minutes = numbers[0];
    case 2:
      minutes = numbers[0];
      seconds = numbers[1];
    default:
      hours = numbers[0];
      minutes = numbers[1];
      seconds = numbers[2];
  }
  if (numbers.length >= 2 && seconds >= 60) return null;
  if (numbers.length == 3 && minutes >= 60) return null;
  return Duration(hours: hours, minutes: minutes, seconds: seconds);
}
