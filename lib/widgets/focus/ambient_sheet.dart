import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/ambient_sound.dart';
import '../../models/domain.dart';
import '../../services/ambient/ambient_controller.dart';
import '../../services/ambient/ambient_engine.dart'
    show AmbientProblem, AmbientSource;
import '../../services/ambient/custom_track_store.dart';
import '../../store/meridian_store.dart';
import '../../theme/app_theme.dart';
import '../../utils/bidi_utils.dart';
import '../shared/buttons.dart';
import '../shared/confirm_dialog.dart';
import '../shared/field_label.dart';

IconData ambientIcon(AmbientSound sound) => switch (sound) {
      AmbientSound.rain => Icons.water_drop,
      AmbientSound.waves => Icons.waves,
      AmbientSound.fire => Icons.local_fire_department,
      AmbientSound.whiteNoise => Icons.graphic_eq,
      AmbientSound.pinkNoise => Icons.blur_on,
      AmbientSound.brownNoise => Icons.equalizer,
    };

String ambientLabel(AppLocalizations l10n, AmbientSound sound) =>
    switch (sound) {
      AmbientSound.rain => l10n.ambientRain,
      AmbientSound.waves => l10n.ambientWaves,
      AmbientSound.fire => l10n.ambientFire,
      AmbientSound.whiteNoise => l10n.ambientWhiteNoise,
      AmbientSound.pinkNoise => l10n.ambientPinkNoise,
      AmbientSound.brownNoise => l10n.ambientBrownNoise,
    };

String ambientProblemText(AppLocalizations l10n, AmbientProblem problem) =>
    switch (problem) {
      AmbientProblem.unavailable => l10n.ambientUnavailable,
      AmbientProblem.fileMissing => l10n.ambientFileMissing,
      AmbientProblem.fileUnreadable => l10n.ambientPlayFailed,
    };

/// The saved song that is selected, if any.
AmbientTrack? _selectedTrack(UserSettings settings) {
  final file = settings.ambientCustomFile;
  if (file == null || file.isEmpty) return null;
  for (final t in settings.ambientLibrary) {
    if (t.fileName == file) return t;
  }
  return null;
}

/// "Off", "Rain" or the title of the user's song.
String ambientSelectionLabel(AppLocalizations l10n, UserSettings settings) {
  final selection = AmbientSelection.fromSettings(settings);
  if (selection.isCustom) {
    final track = _selectedTrack(settings);
    final name = track?.title ?? settings.ambientCustomName;
    return (name == null || name.isEmpty) ? l10n.ambientMyMusic : name;
  }
  final sound = selection.sound;
  return sound == null ? l10n.ambientOff : ambientLabel(l10n, sound);
}

/// The row under the timer that shows the current sound and opens the sheet.
class AmbientEntryCard extends StatelessWidget {
  const AmbientEntryCard({
    super.key,
    required this.controller,
    required this.settings,
    required this.onTap,
  });

  final AmbientController controller;
  final UserSettings settings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final l10n = AppLocalizations.of(context)!;
    final selection = AmbientSelection.fromSettings(settings);
    final label = ambientSelectionLabel(l10n, settings);
    final icon = selection.isCustom
        ? Icons.library_music
        : (selection.sound != null
            ? ambientIcon(selection.sound!)
            : Icons.volume_off);

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final playing = controller.isPlaying;
        return Semantics(
          button: true,
          label: '${l10n.ambientTitle}: $label',
          excludeSemantics: true,
          onTap: onTap,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: playing ? c.primaryText : c.border),
              ),
              child: Row(
                children: [
                  Icon(icon,
                      size: 20, color: playing ? c.primaryText : c.textDim),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l10n.ambientTitle,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: c.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: c.textDim),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.tune, size: 18, color: c.textFaint),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Opens the sound sheet. While it is open, tapping a sound plays it so the
/// user can hear it; closing the sheet stops that preview unless a focus
/// session is running.
Future<void> showAmbientSheet(
  BuildContext context, {
  required AmbientController controller,
  required AmbientCustomStore customStore,
}) async {
  try {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          _AmbientSheet(controller: controller, customStore: customStore),
    );
  } finally {
    controller.setPreviewing(false);
  }
}

class _AmbientSheet extends StatefulWidget {
  const _AmbientSheet({required this.controller, required this.customStore});

  final AmbientController controller;
  final AmbientCustomStore customStore;

  @override
  State<_AmbientSheet> createState() => _AmbientSheetState();
}

class _AmbientSheetState extends State<_AmbientSheet> {
  late double _volume;
  bool _busy = false;
  String? _error;

  /// Length of each song, filled in as they are selected (reading it needs the
  /// audio engine, so it is not stored).
  final Map<String, Duration> _durations = {};
  final Set<String> _readingDuration = {};

  /// Slider position while the finger is on it, in seconds.
  double? _dragValue;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _volume = clampAmbientVolume(context.read<MeridianStore>().settings.ambientVolume);
    // Moves the playhead on the slider while a song plays.
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted && _dragValue == null && widget.controller.isPlaying) {
        setState(() {});
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final track = _selectedTrack(context.read<MeridianStore>().settings);
      if (track != null) unawaited(_ensureDuration(track));
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  /// Saves the change, tells the controller and (optionally) previews it.
  /// [preview] null leaves the preview as it is.
  void _apply(UserSettings Function(UserSettings) patch, {bool? preview}) {
    final store = context.read<MeridianStore>();
    store.updateSettings(patch);
    widget.controller.setSelection(AmbientSelection.fromSettings(store.settings));
    if (preview != null) widget.controller.setPreviewing(preview);
  }

  Future<void> _ensureDuration(AmbientTrack track) async {
    final name = track.fileName;
    if (_durations.containsKey(name) || !_readingDuration.add(name)) return;
    try {
      final path = await widget.customStore.pathFor(name);
      if (path == null) return;
      final d = await widget.controller.durationOf(AmbientSource.file(path));
      if (mounted && d != null) setState(() => _durations[name] = d);
    } finally {
      _readingDuration.remove(name);
    }
  }

  void _pickBuiltIn(AmbientSound? sound) {
    setState(() {
      _error = null;
      _dragValue = null;
    });
    _apply((s) => s.copyWith(ambientSound: sound?.id), preview: sound != null);
  }

  /// Tapping a song selects it and plays it; tapping the selected one again
  /// plays / pauses it.
  void _tapTrack(AmbientTrack track, {required bool selected}) {
    if (selected) {
      widget.controller.togglePlayback();
      return;
    }
    setState(() {
      _error = null;
      _dragValue = null;
    });
    _apply(
      (s) => s.copyWith(
        ambientSound: kAmbientCustomId,
        ambientCustomFile: track.fileName,
        ambientCustomName: track.title,
      ),
      preview: true,
    );
    unawaited(_ensureDuration(track));
  }

  Future<void> _pickSong() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context)!;
    final settings = context.read<MeridianStore>().settings;
    if (settings.ambientLibrary.length >= kAmbientMaxTracks) {
      setState(() => _error = l10n.ambientLibraryFull(kAmbientMaxTracks));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    ImportResult result;
    try {
      result = await widget.customStore.pickAndImport(library: settings.ambientLibrary);
    } catch (_) {
      result = const ImportResult.failed(ImportFailure.copyFailed);
    }
    if (!mounted) return;
    setState(() => _busy = false);

    if (result.cancelled) return;
    final track = result.track;
    if (track == null) {
      setState(() {
        _error = result.failure == ImportFailure.unsupported
            ? l10n.ambientUnsupportedFile
            : l10n.ambientImportFailed;
      });
      return;
    }

    if (result.alreadySaved) {
      // Already in the list: just select it.
      final current = context.read<MeridianStore>().settings;
      for (final t in current.ambientLibrary) {
        if (t.fileName == track.fileName) {
          _tapTrack(t, selected: false);
          return;
        }
      }
    }

    setState(() => _dragValue = null);
    _apply(
      (s) => s.copyWith(
        ambientSound: kAmbientCustomId,
        ambientCustomFile: track.fileName,
        ambientCustomName: track.title,
        // Newest first.
        ambientLibrary: [
          AmbientTrack(
            fileName: track.fileName,
            title: track.title,
            bytes: track.bytes,
          ),
          ...s.ambientLibrary,
        ],
      ),
      preview: true,
    );
    final saved = _selectedTrack(context.read<MeridianStore>().settings);
    if (saved != null) unawaited(_ensureDuration(saved));
  }

  void _confirmRemove(AmbientTrack track) {
    final l10n = AppLocalizations.of(context)!;
    showMrdConfirm(
      context,
      title: l10n.ambientRemoveSongTitle,
      description: l10n.ambientRemoveSongBody,
      confirmLabel: l10n.ambientRemoveSong,
      icon: Icons.music_off,
      onConfirm: () => _removeTrack(track),
    );
  }

  void _removeTrack(AmbientTrack track) {
    if (!mounted) return;
    final wasSelected =
        context.read<MeridianStore>().settings.ambientCustomFile == track.fileName;
    setState(() {
      _error = null;
      _dragValue = null;
      _durations.remove(track.fileName);
    });
    _apply(
      (s) => s.copyWith(
        ambientLibrary: [
          for (final t in s.ambientLibrary)
            if (t.fileName != track.fileName) t,
        ],
        ambientSound: wasSelected && s.ambientSound == kAmbientCustomId
            ? null
            : s.ambientSound,
        ambientCustomFile: wasSelected ? null : s.ambientCustomFile,
        ambientCustomName: wasSelected ? null : s.ambientCustomName,
      ),
      preview: wasSelected ? false : null,
    );
    _deleteFilesLater([track.fileName]);
  }

  /// Waits for the audio engine to let go of the file (it fades out first).
  void _deleteFilesLater(List<String> fileNames) {
    final store = widget.customStore;
    unawaited(Future<void>.delayed(
      const Duration(seconds: 2),
      () => store.deleteFiles(fileNames),
    ));
  }

  /// Saves [seconds] as the point the song starts from (and repeats to), and
  /// moves the playhead there if it is playing.
  void _commitStart(AmbientTrack track, Duration total, double seconds) {
    var start = Duration(milliseconds: (seconds * 1000).round());
    final latest = maxAmbientStart(total);
    if (start > latest) start = latest;
    setState(() => _dragValue = null);
    _apply(
      (s) => s.copyWith(
        ambientLibrary: [
          for (final t in s.ambientLibrary)
            if (t.fileName == track.fileName)
              t.copyWith(startMs: start.inMilliseconds)
            else
              t,
        ],
      ),
    );
    widget.controller.seekTo(start);
  }

  /// Lets the user type the start time ("5:00") instead of dragging for it.
  Future<void> _editStart(AmbientTrack track, Duration total) async {
    final picked = await showDialog<Duration>(
      context: context,
      builder: (_) => _StartTimeDialog(
        initial: track.start,
        max: maxAmbientStart(total),
      ),
    );
    if (picked != null && mounted) {
      _commitStart(track, total, picked.inMilliseconds / 1000.0);
    }
  }

  void _onVolumeChanged(double value) {
    setState(() => _volume = value);
    widget.controller.setSelection(widget.controller.selection.withVolume(value));
  }

  void _onVolumeChangeEnd(double value) {
    context
        .read<MeridianStore>()
        .updateSettings((s) => s.copyWith(ambientVolume: value));
  }

  /// Play / pause, the position slider and the "starts at" line, shown under
  /// the selected song.
  Widget _controlsFor(
    MeridianColors c,
    AppLocalizations l10n,
    AmbientTrack track,
  ) {
    final known = _durations[track.fileName];
    final total = known ?? Duration.zero;
    final playing = widget.controller.isPlaying;
    final totalSec = total.inMilliseconds / 1000.0;
    // The length is read from the audio engine, so it can be unknown for a
    // moment (or for good if the file cannot be read): then only play / pause
    // is offered.
    final canSeek = known != null && totalSec >= 1;

    double sliderValue = track.startMs / 1000.0;
    if (_dragValue != null) {
      sliderValue = _dragValue!;
    } else if (playing) {
      final pos = widget.controller.position;
      if (pos != null) sliderValue = pos.inMilliseconds / 1000.0;
    }
    if (canSeek) sliderValue = sliderValue.clamp(0.0, totalSec).toDouble();

    final shown = Duration(milliseconds: (sliderValue * 1000).round());

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _RoundPlayButton(
                playing: playing,
                tooltip: playing ? l10n.ambientPause : l10n.ambientPlay,
                onTap: widget.controller.togglePlayback,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: canSeek
                    ? Semantics(
                        label: l10n.ambientStartPosition,
                        child: Slider(
                          value: sliderValue,
                          min: 0,
                          max: totalSec,
                          activeColor: c.primary,
                          inactiveColor: c.border,
                          semanticFormatterCallback: (v) =>
                              formatAmbientTime(Duration(seconds: v.round())),
                          onChanged: (v) => setState(() => _dragValue = v),
                          onChangeEnd: (v) => _commitStart(track, total, v),
                        ),
                      )
                    : const SizedBox(height: 40),
              ),
            ],
          ),
          if (canSeek)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 50),
              child: Row(
                children: [
                  Text(
                    formatAmbientTime(shown),
                    style: TextStyle(fontSize: 11.5, color: c.textDim),
                  ),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Semantics(
                            button: true,
                            label: l10n.ambientStartTimeTitle,
                            child: InkWell(
                              onTap: () => _editStart(track, total),
                              borderRadius: BorderRadius.circular(14),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 7),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.edit_outlined,
                                        size: 13, color: c.primaryText),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        l10n.ambientStartsAt(
                                            formatAmbientTime(track.start)),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: c.primaryText,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (track.startMs > 0)
                          IconButton(
                            tooltip: l10n.ambientFromBeginning,
                            visualDensity: VisualDensity.compact,
                            iconSize: 18,
                            onPressed: () => _commitStart(track, total, 0),
                            icon: Icon(Icons.restart_alt, color: c.primaryText),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    formatAmbientTime(total),
                    style: TextStyle(fontSize: 11.5, color: c.textDim),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final l10n = AppLocalizations.of(context)!;
    final settings = context.watch<MeridianStore>().settings;
    final selection = AmbientSelection.fromSettings(settings);
    final library = settings.ambientLibrary;
    final selectedFile = settings.ambientCustomFile;

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final problem = widget.controller.problem;
        final message = _error ??
            (problem == null ? null : ambientProblemText(l10n, problem));
        final playing = widget.controller.isPlaying;

        return Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom),
          child: Container(
            decoration: BoxDecoration(
              color: c.bgElevated,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(20)),
              border: Border.all(color: c.border),
            ),
            constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.85),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: c.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          l10n.ambientTitle,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: c.text,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.closeTooltip,
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(Icons.close, color: c.textDim),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(builder: (context, box) {
                    const gap = 10.0;
                    final width = (box.maxWidth - gap * 2) / 3;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        _SoundTile(
                          width: width,
                          icon: Icons.volume_off,
                          label: l10n.ambientOff,
                          selected: selection.isNone,
                          onTap: () => _pickBuiltIn(null),
                        ),
                        for (final sound in AmbientSound.values)
                          _SoundTile(
                            width: width,
                            icon: ambientIcon(sound),
                            label: ambientLabel(l10n, sound),
                            selected: selection.sound == sound,
                            onTap: () => _pickBuiltIn(sound),
                          ),
                      ],
                    );
                  }),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(child: FieldLabel(l10n.ambientMyMusic, c: c)),
                      if (library.isNotEmpty)
                        TextButton.icon(
                          onPressed: _busy ? null : _pickSong,
                          icon: Icon(Icons.add, size: 18, color: c.primaryText),
                          label: Text(
                            l10n.ambientAddSong,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: c.primaryText,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (library.isEmpty)
                    MrdIconButton(
                      onTap: _busy ? null : _pickSong,
                      icon: Icons.folder_open,
                      label: l10n.ambientPickSong,
                      expand: true,
                    )
                  else
                    for (final track in library) ...[
                      Builder(builder: (context) {
                        final selected = selection.isCustom &&
                            track.fileName == selectedFile;
                        return _TrackRow(
                          title: track.title,
                          selected: selected,
                          playing: selected && playing,
                          removeTooltip: l10n.ambientRemoveSong,
                          onTap: () => _tapTrack(track, selected: selected),
                          onRemove: _busy ? null : () => _confirmRemove(track),
                          controls: selected
                              ? _controlsFor(c, l10n, track)
                              : null,
                        );
                      }),
                      const SizedBox(height: 8),
                    ],
                  if (_busy)
                    const Padding(
                      padding: EdgeInsets.only(top: 2, bottom: 6),
                      child: LinearProgressIndicator(minHeight: 3),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.ambientCustomHint,
                    style: TextStyle(fontSize: 12, color: c.textFaint),
                  ),
                  const SizedBox(height: 20),
                  FieldLabel(l10n.ambientVolume, c: c),
                  Row(
                    children: [
                      Icon(Icons.volume_down, size: 20, color: c.textDim),
                      Expanded(
                        child: Slider(
                          value: _volume,
                          activeColor: c.primary,
                          inactiveColor: c.border,
                          semanticFormatterCallback: (v) =>
                              '${(v * 100).round()}%',
                          onChanged: _onVolumeChanged,
                          onChangeEnd: _onVolumeChangeEnd,
                        ),
                      ),
                      Icon(Icons.volume_up, size: 20, color: c.textDim),
                    ],
                  ),
                  if (message != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      message,
                      style: TextStyle(fontSize: 12.5, color: c.dangerText),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    l10n.ambientHint,
                    style: TextStyle(fontSize: 12, color: c.textFaint),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// One saved song. The title is a single line (first words, then "…") in its
/// own reading direction, so a long Arabic + English title can never spill out
/// of the row.
class _TrackRow extends StatelessWidget {
  const _TrackRow({
    required this.title,
    required this.selected,
    required this.playing,
    required this.removeTooltip,
    required this.onTap,
    required this.onRemove,
    this.controls,
  });

  final String title;
  final bool selected;
  final bool playing;
  final String removeTooltip;
  final VoidCallback onTap;
  final VoidCallback? onRemove;
  final Widget? controls;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    return Material(
      color: selected ? c.primaryBg : c.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? c.primaryText : c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            selected: selected,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(
                    start: 14, end: 4, top: 6, bottom: 6),
                child: Row(
                  children: [
                    Icon(
                      playing ? Icons.graphic_eq : Icons.music_note,
                      size: 22,
                      color: selected ? c.primaryText : c.textDim,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        // One line: just the first words, then "…". Long-press
                        // shows the whole name.
                        child: Tooltip(
                          message: title,
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.start,
                            textDirection: detectTextDirection(
                              title,
                              fallback: Directionality.of(context),
                            ),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: selected ? c.primaryText : c.text,
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: removeTooltip,
                      onPressed: onRemove,
                      icon: Icon(Icons.delete_outline, color: c.textDim),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (controls != null) controls!,
        ],
      ),
    );
  }
}

/// "Start time" prompt: type 5, 5:00 or 2:30. A bare number is minutes.
class _StartTimeDialog extends StatefulWidget {
  const _StartTimeDialog({required this.initial, required this.max});

  final Duration initial;
  final Duration max;

  @override
  State<_StartTimeDialog> createState() => _StartTimeDialogState();
}

class _StartTimeDialogState extends State<_StartTimeDialog> {
  late final TextEditingController _ctrl =
      TextEditingController(text: formatAmbientTime(widget.initial));
  bool _bad = false;

  @override
  void initState() {
    super.initState();
    // Selected, so typing replaces it.
    _ctrl.selection =
        TextSelection(baseOffset: 0, extentOffset: _ctrl.text.length);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _save() {
    final t = parseAmbientTime(_ctrl.text);
    if (t == null || t > widget.max) {
      setState(() => _bad = true);
      return;
    }
    Navigator.of(context).pop(t);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      backgroundColor: c.bgElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: c.border),
      ),
      title: Text(
        l10n.ambientStartTimeTitle,
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: c.text),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _ctrl,
            autofocus: true,
            textDirection: TextDirection.ltr,
            keyboardType: TextInputType.datetime,
            textInputAction: TextInputAction.done,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹:：]')),
              LengthLimitingTextInputFormatter(8),
            ],
            style: TextStyle(color: c.text, fontSize: 18),
            decoration: mrdInputDecoration(c, hint: '5:00', error: _bad),
            onChanged: (_) {
              if (_bad) setState(() => _bad = false);
            },
            onSubmitted: (_) => _save(),
          ),
          if (_bad)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  l10n.ambientStartTimeInvalid(formatAmbientTime(widget.max)),
                  style: TextStyle(color: c.dangerText, fontSize: 12, height: 1.35),
                ),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancelLabel, style: TextStyle(color: c.textDim)),
        ),
        TextButton(
          onPressed: _save,
          child: Text(
            l10n.saveLabel,
            style: TextStyle(color: c.primaryText, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _RoundPlayButton extends StatelessWidget {
  const _RoundPlayButton({
    required this.playing,
    required this.tooltip,
    required this.onTap,
  });

  final bool playing;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: c.primary,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(
              playing ? Icons.pause : Icons.play_arrow,
              color: c.primaryInk,
            ),
          ),
        ),
      ),
    );
  }
}

class _SoundTile extends StatelessWidget {
  const _SoundTile({
    required this.width,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final double width;
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final foreground = selected ? c.primaryText : c.textDim;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: width,
          height: 76,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: selected ? c.primaryBg : c.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? c.primaryText : c.border),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 24, color: foreground),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: selected ? c.primaryText : c.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
