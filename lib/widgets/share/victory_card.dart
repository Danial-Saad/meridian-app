import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/victory_stats.dart';
import '../../theme/app_theme.dart';
import '../../utils/format_utils.dart';
import '../shared/meridian_logo.dart';

/// Shapes the card can be exported in.
enum VictoryCardFormat {
  /// 9:16, for Instagram / WhatsApp / TikTok stories (exported at 1080 x 1920).
  story(360, 640),

  /// 1:1, for a feed post (exported at 1080 x 1080).
  post(360, 360);

  const VictoryCardFormat(this.width, this.height);

  /// Logical size; the export multiplies it by 3.
  final double width;
  final double height;
}

/// 270 -> "4h 30m", 120 -> "2h", 25 -> "25m". (The app-wide short format prints
/// "0h 25m" for under an hour, which looks wrong on a poster.)
String formatVictoryDuration(int minutes) {
  final m = minutes < 0 ? 0 : minutes;
  final h = m ~/ 60;
  final r = m % 60;
  if (h == 0) return '${r}m';
  if (r == 0) return '${h}h';
  return '${h}h ${r}m';
}

const _ink = Colors.white;
const _inkSoft = Color(0xB3FFFFFF); // 70 %
const _inkFaint = Color(0x80FFFFFF); // 50 %
const _sky = Color(0xFF7DD3FC);

/// The daily "victory card": a dark, glassy, minimal poster of the day's
/// numbers with Alex and the app's name, made to be posted.
///
/// It paints its own dark look whatever the app theme is (it is a picture, not
/// a screen), so it always has the same premium feel. It has a fixed logical
/// size ([VictoryCardFormat]); put it inside a `FittedBox` to show it smaller,
/// and in a `RepaintBoundary` to export it.
class VictoryCard extends StatelessWidget {
  const VictoryCard({
    super.key,
    required this.stats,
    this.format = VictoryCardFormat.story,
  });

  final VictoryStats stats;
  final VictoryCardFormat format;

  bool get _story => format == VictoryCardFormat.story;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final themeController = context.watch<ThemeController?>();
    final isPink = themeController?.appThemeMode == AppThemeMode.pinkPurple;
    final mascotAsset = isPink
        ? 'assets/illustrations/mascot_tasks_luna.webp'
        : 'assets/illustrations/mascot_tasks_alex.webp';

    // The headline: focus time when there is some, otherwise the task count.
    final focusLed = stats.focusMinutes > 0;
    final bigValue =
        focusLed ? formatVictoryDuration(stats.focusMinutes) : '${stats.tasksDone}';
    final bigLabel = focusLed ? l10n.focusTimeLabel : l10n.tasksDoneStatLabel;

    // The small numbers in the glass panel (only the ones worth showing).
    final items = <_StatItem>[
      if (focusLed && stats.tasksDone > 0)
        _StatItem('${stats.tasksDone}', l10n.tasksDoneStatLabel),
      if (stats.streakDays >= 2)
        _StatItem('${stats.streakDays}', l10n.victoryDayStreak),
      if (stats.habitsDone > 0)
        _StatItem('${stats.habitsDone}', l10n.victoryHabitsDone),
    ];

    final pad = _story ? 28.0 : 24.0;
    // Letter-spacing pulls Arabic letters apart (they are meant to join), so
    // the airy spacing of the small caps lines is only used for other scripts.
    final spaced = Localizations.localeOf(context).languageCode != 'ar';

    return SizedBox(
      width: format.width,
      height: format.height,
      child: ClipRect(
        child: Stack(
          children: [
            // Deep midnight gradient...
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFF060914),
                      Color(0xFF0B1226),
                      Color(0xFF111B3D),
                    ],
                  ),
                ),
              ),
            ),
            // ...with three soft coloured glows behind the glass.
            const Positioned(
              top: -90,
              left: -70,
              child: _Glow(size: 300, color: Color(0xFF3B82F6), alpha: 0.55),
            ),
            Positioned(
              top: _story ? 240 : 110,
              right: -120,
              child: const _Glow(size: 320, color: Color(0xFF8B5CF6), alpha: 0.38),
            ),
            const Positioned(
              bottom: -130,
              left: -50,
              child: _Glow(size: 330, color: Color(0xFF06B6D4), alpha: 0.28),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(pad, pad + 4, pad, pad),
              child: _story
                  ? _storyLayout(context, l10n, bigValue, bigLabel, items, spaced, mascotAsset)
                  : _postLayout(context, l10n, bigValue, bigLabel, items, spaced, mascotAsset),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, AppLocalizations l10n) {
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: Image.asset(meridianLogoAsset(context),
              width: 34, height: 34, fit: BoxFit.cover),
        ),
        const SizedBox(width: 10),
        const Text(
          'Meridian',
          style: TextStyle(
              color: _ink,
              fontSize: 18,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4),
        ),
        const Spacer(),
        Flexible(
          child: Text(
            fmtDate(stats.date, l10n),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _inkFaint, fontSize: 12),
          ),
        ),
      ],
    );
  }

  Widget _headline(AppLocalizations l10n, String value, String label,
      double size, bool spaced) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.victoryCardKicker,
          style: TextStyle(
              color: _sky,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              letterSpacing: spaced ? 2.2 : 0),
        ),
        const SizedBox(height: 8),
        // Shrinks instead of overflowing for a very long number ("12h 59m").
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (rect) => const LinearGradient(
              colors: [Colors.white, Color(0xFF93C5FD)],
            ).createShader(rect),
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                  color: _ink,
                  fontSize: size,
                  fontWeight: FontWeight.w700,
                  height: 1.1),
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: _inkSoft, fontSize: 16, height: 1.3),
        ),
      ],
    );
  }

  Widget _storyLayout(BuildContext context, AppLocalizations l10n, String value, String label,
      List<_StatItem> items, bool spaced, String mascotAsset) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context, l10n),
        const SizedBox(height: 44),
        _headline(l10n, value, label, 68, spaced),
        const SizedBox(height: 26),
        if (items.isNotEmpty) _GlassPanel(items: items, valueSize: 26),
        // Mascot fills what is left, standing on the footer.
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 6),
            child: Image.asset(
              mascotAsset,
              fit: BoxFit.contain,
              alignment: Alignment.bottomCenter,
            ),
          ),
        ),
        Text(
          l10n.victoryTagline,
          textAlign: TextAlign.center,
          style: TextStyle(
              color: _inkFaint, fontSize: 13, letterSpacing: spaced ? 0.6 : 0),
        ),
      ],
    );
  }

  Widget _postLayout(BuildContext context, AppLocalizations l10n, String value, String label,
      List<_StatItem> items, bool spaced, String mascotAsset) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context, l10n),
        const SizedBox(height: 14),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: _headline(l10n, value, label, 54, spaced)),
              const SizedBox(width: 8),
              SizedBox(
                width: 104,
                child: Image.asset(
                  mascotAsset,
                  fit: BoxFit.contain,
                  alignment: Alignment.bottomCenter,
                ),
              ),
            ],
          ),
        ),
        if (items.isNotEmpty) ...[
          const SizedBox(height: 10),
          _GlassPanel(items: items, valueSize: 22),
        ],
      ],
    );
  }
}

class _StatItem {
  const _StatItem(this.value, this.label);
  final String value;
  final String label;
}

/// A frosted panel holding the small numbers. Painted as translucent white
/// over the glows (no real blur), so it exports the same on every device.
class _GlassPanel extends StatelessWidget {
  const _GlassPanel({required this.items, required this.valueSize});

  final List<_StatItem> items;
  final double valueSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x24FFFFFF), Color(0x0AFFFFFF)],
        ),
        border: Border.all(color: const Color(0x29FFFFFF)),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0)
                const VerticalDivider(
                    width: 1, thickness: 1, color: Color(0x1FFFFFFF)),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          items[i].value,
                          maxLines: 1,
                          style: TextStyle(
                              color: _ink,
                              fontSize: valueSize,
                              fontWeight: FontWeight.w700,
                              height: 1.15),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        items[i].label,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: _inkSoft, fontSize: 11.5, height: 1.25),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A round colour that fades to nothing at its edge.
class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.color, required this.alpha});

  final double size;
  final Color color;
  final double alpha;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color.withValues(alpha: alpha), color.withValues(alpha: 0)],
        ),
      ),
    );
  }
}
