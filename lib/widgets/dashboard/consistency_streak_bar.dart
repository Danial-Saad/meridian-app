import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../analysis/consistency_heatmap_math.dart';
import '../../l10n/app_localizations.dart';
import '../../store/meridian_store.dart';
import '../../theme/app_theme.dart';
import '../../utils/format_utils.dart';

/// A sleek mini consistency momentum bar for the Today dashboard.
/// Highlights the current streak and the last 7 days of activity,
/// inviting the user to explore the full Heatmap in Analytics.
class ConsistencyStreakBar extends StatelessWidget {
  final VoidCallback onTap;

  const ConsistencyStreakBar({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final store = context.watch<MeridianStore>();
    final l10n = AppLocalizations.of(context)!;

    final weekStart = store.settings.weekStart;
    final now = DateTime.now();

    final matrix = buildHeatmapMatrix(
      tasks: store.tasks,
      focusLog: store.focusLog,
      habits: store.habits,
      now: now,
      weekStart: weekStart,
      weeksCount: 4, // 4 weeks for quick stats
    );

    final stats = matrix.stats;

    // Grab the last 7 days up to today
    final today = DateTime(now.year, now.month, now.day);
    final last7Days = <DateTime>[
      for (var i = 6; i >= 0; i--) addDays(today, -i),
    ];

    final dayDataMap = <String, HeatmapDay>{
      for (final d in matrix.pastAndTodayDays) d.dateKey: d,
    };

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: stats.currentStreak > 0
              ? c.warning.withValues(alpha: 0.08)
              : c.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: stats.currentStreak > 0
                ? c.warning.withValues(alpha: 0.3)
                : c.border,
          ),
        ),
        child: Row(
          children: [
            // Streak Flame / Icon
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: stats.currentStreak > 0
                    ? c.warning.withValues(alpha: 0.18)
                    : c.surfaceHover,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Text(
                  stats.currentStreak > 0 ? '🔥' : '🐺',
                  style: const TextStyle(fontSize: 18),
                ),
              ),
            ),
            const SizedBox(width: 10),

            // Streak Title & Subtitle
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '${stats.currentStreak} ${l10n.daysWord(stats.currentStreak)}',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: stats.currentStreak > 0 ? c.text : c.textDim,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '· ${l10n.currentStreakLabel}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: c.textFaint,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.consistencyStripTitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: c.textDim,
                    ),
                  ),
                ],
              ),
            ),

            // Mini 7-day dot strip
            Row(
              mainAxisSize: MainAxisSize.min,
              children: last7Days.map((date) {
                final key = dayKey(date);
                final d = dayDataMap[key];
                final isToday = key == dayKey(today);
                final hasActivity = d != null && d.hasActivity;

                return Container(
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: hasActivity
                        ? c.primary
                        : (isToday ? Colors.transparent : c.surfaceHover),
                    border: Border.all(
                      color: isToday
                          ? c.primary
                          : (hasActivity
                              ? Colors.transparent
                              : c.border.withValues(alpha: 0.5)),
                      width: isToday ? 1.4 : 0.8,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(width: 6),
            Icon(Icons.chevron_right, size: 18, color: c.textFaint),
          ],
        ),
      ),
    );
  }
}
