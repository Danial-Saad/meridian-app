import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../models/ambient_sound.dart';
import '../../models/domain.dart';

class ImportedTrack {
  const ImportedTrack({
    required this.fileName,
    required this.title,
    this.bytes = 0,
  });

  /// Name of the copy inside the app's ambient folder.
  final String fileName;

  /// What the user sees ("Rain on the roof").
  final String title;

  /// Size of the stored copy.
  final int bytes;
}

enum ImportFailure { unsupported, copyFailed }

class ImportResult {
  const ImportResult.imported(this.track)
      : failure = null,
        alreadySaved = false;

  /// The picked song is one the user already has: nothing was copied, [track]
  /// is the existing entry.
  const ImportResult.existing(this.track)
      : failure = null,
        alreadySaved = true;
  const ImportResult.failed(this.failure)
      : track = null,
        alreadySaved = false;
  const ImportResult.cancelled()
      : track = null,
        failure = null,
        alreadySaved = false;

  final ImportedTrack? track;
  final ImportFailure? failure;
  final bool alreadySaved;

  bool get cancelled => track == null && failure == null;
}

/// The user's own songs for Focus mode. A picked file is *copied* into the
/// app's private storage, so it keeps working if the original is moved or
/// deleted, and no storage permission is ever needed. Which songs exist (and
/// their titles and start points) lives in the settings, see [AmbientTrack].
class AmbientCustomStore {
  Future<Directory> _folder() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'ambient'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Absolute path of a stored song, or null when it is gone. Only plain file
  /// names are accepted, so a hand-edited backup cannot point outside the folder.
  Future<String?> pathFor(String fileName) async {
    if (fileName.isEmpty || fileName != p.basename(fileName)) return null;
    try {
      final file = File(p.join((await _folder()).path, fileName));
      return await file.exists() ? file.path : null;
    } catch (_) {
      return null;
    }
  }

  /// Opens the system file picker, validates the choice and copies it in.
  /// A song the user already has (same name and size as one in [library] whose
  /// copy still exists) is not copied again.
  Future<ImportResult> pickAndImport({
    List<AmbientTrack> library = const [],
  }) async {
    final picked = await FilePicker.pickFiles(
      type: FileType.audio,
    );
    if (picked.isEmpty) {
      return const ImportResult.cancelled();
    }
    final file = picked.single;
    final source = file.path;
    if (source == null) {
      return const ImportResult.failed(ImportFailure.copyFailed);
    }
    if (!isSupportedAmbientFile(file.name)) {
      return const ImportResult.failed(ImportFailure.unsupported);
    }
    try {
      final title = ambientTitleFromFileName(file.name);
      final bytes = await File(source).length();

      // The same song again: reuse the copy we already have.
      for (final t in library) {
        if (t.bytes == bytes && t.title == title && await pathFor(t.fileName) != null) {
          await _dropPickerCache(source);
          return ImportResult.existing(
            ImportedTrack(fileName: t.fileName, title: t.title, bytes: t.bytes),
          );
        }
      }

      final dir = await _folder();
      final ext = p.extension(file.name).toLowerCase();
      // A new name every time, so a song never reuses a path the audio engine
      // may still have open.
      final stored = 'custom_${DateTime.now().millisecondsSinceEpoch}$ext';
      final target = File(p.join(dir.path, stored));
      try {
        await File(source).copy(target.path);
      } catch (_) {
        // Do not leave half a song behind.
        try {
          if (await target.exists()) await target.delete();
        } catch (_) {}
        rethrow;
      }
      await _dropPickerCache(source);

      return ImportResult.imported(
        ImportedTrack(fileName: stored, title: title, bytes: bytes),
      );
    } catch (e) {
      debugPrint('Ambient: import failed: $e');
      return const ImportResult.failed(ImportFailure.copyFailed);
    }
  }

  /// On Android the picker already made a cache copy: drop it, we have ours.
  Future<void> _dropPickerCache(String source) async {
    try {
      final cache = await getTemporaryDirectory();
      if (p.isWithin(cache.path, source)) await File(source).delete();
    } catch (_) {}
  }

  /// Deletes the stored copies named in [fileNames]. Best effort: a file the
  /// audio engine still holds (Windows) just stays until the song is removed
  /// again. Only those exact names are touched, never the rest of the folder.
  Future<void> deleteFiles(Iterable<String> fileNames) async {
    for (final name in fileNames) {
      if (name.isEmpty || name != p.basename(name)) continue;
      try {
        final file = File(p.join((await _folder()).path, name));
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
  }
}
