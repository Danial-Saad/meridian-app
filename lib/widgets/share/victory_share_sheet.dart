import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/victory_stats.dart';
import '../../services/victory_card_export.dart';
import '../../store/meridian_store.dart';
import '../../theme/app_theme.dart';
import 'victory_card.dart';

/// Opens the "share today's win" sheet: a preview of the victory card, a
/// Story / Post switch, and Save / Share buttons.
Future<void> showVictoryShareSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _VictorySheet(),
  );
}

class _VictorySheet extends StatefulWidget {
  const _VictorySheet();

  @override
  State<_VictorySheet> createState() => _VictorySheetState();
}

class _VictorySheetState extends State<_VictorySheet> {
  final GlobalKey _cardKey = GlobalKey();
  late final VictoryStats _stats;
  VictoryCardFormat _format = VictoryCardFormat.story;
  bool _busy = false;
  String? _status;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    final store = context.read<MeridianStore>();
    _stats = VictoryStats.fromData(
      stats: store.stats,
      habits: store.habits,
      tasks: store.tasks,
      focusLog: store.focusLog,
      now: DateTime.now(),
    );
  }

  void _setStatus(String? text, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _status = text;
      _statusIsError = error;
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = null;
    });
    final failed = AppLocalizations.of(context)!.victoryFailedToast;
    try {
      await action();
    } catch (e) {
      debugPrint('Victory card export failed: $e');
      _setStatus(failed, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() => _run(() async {
        final l10n = AppLocalizations.of(context)!;
        final png = await VictoryCardExport.capture(_cardKey);
        if (png == null) throw StateError('card not on screen');
        final path = await VictoryCardExport.saveToDevice(png);
        _setStatus(path == null
            ? l10n.victorySavedToast
            : l10n.victorySavedToFolderToast(path));
      });

  Future<void> _share() => _run(() async {
        final l10n = AppLocalizations.of(context)!;
        final png = await VictoryCardExport.capture(_cardKey);
        if (png == null) throw StateError('card not on screen');
        await VictoryCardExport.share(png, text: l10n.victoryShareText);
      });

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final l10n = AppLocalizations.of(context)!;
    final screen = MediaQuery.of(context).size;
    final previewMaxHeight = (screen.height * 0.5).clamp(260.0, 470.0);

    return Container(
      decoration: BoxDecoration(
        color: c.bgElevated,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border.all(color: c.border),
      ),
      constraints: BoxConstraints(maxHeight: screen.height * 0.92),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: c.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.victorySheetTitle,
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: c.text),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.closeTooltip,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close, color: c.textDim),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _FormatChip(
                      label: l10n.victoryFormatStory,
                      icon: Icons.smartphone,
                      selected: _format == VictoryCardFormat.story,
                      onTap: () =>
                          setState(() => _format = VictoryCardFormat.story),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _FormatChip(
                      label: l10n.victoryFormatPost,
                      icon: Icons.crop_square,
                      selected: _format == VictoryCardFormat.post,
                      onTap: () =>
                          setState(() => _format = VictoryCardFormat.post),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: previewMaxHeight),
                  child: FittedBox(
                    fit: BoxFit.contain,
                    // The rounded corners are only for the preview: the clip is
                    // outside the RepaintBoundary, so the exported picture is a
                    // full-bleed rectangle, as stories want.
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: RepaintBoundary(
                        key: _cardKey,
                        child: VictoryCard(stats: _stats, format: _format),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _save,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: c.primaryText,
                        side: BorderSide(
                            color: c.primaryText.withValues(alpha: 0.5)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(Icons.download, size: 18),
                      label: Text(l10n.victorySaveButton,
                          style: const TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w600)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _busy ? null : _share,
                      style: FilledButton.styleFrom(
                        backgroundColor: c.primary,
                        foregroundColor: c.primaryInk,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: _busy
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: c.primaryInk),
                            )
                          : const Icon(Icons.ios_share, size: 18),
                      label: Text(l10n.victoryShareImageButton,
                          style: const TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ),
              if (_status != null) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _status!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: _statusIsError ? c.dangerText : c.successText,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _FormatChip extends StatelessWidget {
  const _FormatChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final fg = selected ? c.primaryText : c.textDim;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? c.primaryBg : c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
              color: selected ? c.primaryText : c.border,
              width: selected ? 1.4 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: fg),
                const SizedBox(width: 6),
                Text(label,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
