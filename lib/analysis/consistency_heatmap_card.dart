import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/app_localizations.dart';
import '../store/meridian_store.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import 'consistency_heatmap_math.dart';

/// Interactive Life Consistency Heatmap Card
/// Displays GitHub-style multi-week activity across tasks, focus, and habits.
class ConsistencyHeatmapCard extends StatefulWidget {
  const ConsistencyHeatmapCard({super.key});

  @override
  State<ConsistencyHeatmapCard> createState() => _ConsistencyHeatmapCardState();
}

class _ConsistencyHeatmapCardState extends State<ConsistencyHeatmapCard> {
  int _weeksCount = 26; // 16, 26, or 52 weeks
  HeatmapDay? _selectedDay;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToLatest();
    });
  }

  @override
  void didUpdateWidget(covariant ConsistencyHeatmapCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToLatest();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToLatest() {
    if (_scrollController.hasClients &&
        _scrollController.position.hasContentDimensions) {
      final isRtl = Directionality.of(context) == TextDirection.rtl;
      if (isRtl) {
        _scrollController.jumpTo(_scrollController.position.minScrollExtent);
      } else {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final store = context.watch<MeridianStore>();
    final l10n = AppLocalizations.of(context)!;

    final weekStart = store.settings.weekStart; // 0 = Sunday, 1 = Monday
    final matrix = buildHeatmapMatrix(
      tasks: store.tasks,
      focusLog: store.focusLog,
      habits: store.habits,
      now: DateTime.now(),
      weekStart: weekStart,
      weeksCount: _weeksCount,
    );

    final stats = matrix.stats;
    final selected = _selectedDay ??
        matrix.pastAndTodayDays.lastWhere(
          (d) => d.isToday,
          orElse: () => matrix.pastAndTodayDays.last,
        );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Header with Title & Weeks Filter
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: c.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.grid_view_rounded, color: c.primary, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.consistencyHeatmapTitle,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: c.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.consistencyHeatmapSubtitle,
                      style: TextStyle(fontSize: 11.5, color: c.textFaint),
                    ),
                  ],
                ),
              ),
              // Weeks Count Selector
              _buildWeeksToggle(c, l10n),
            ],
          ),
          const SizedBox(height: 16),

          // 2. Alex Mascot Motivation & Streak Strip
          _buildStreakMotivBanner(c, l10n, stats),
          const SizedBox(height: 14),

          // 3. 4-Metrics Quick Overview Row
          _buildMetricsRow(c, l10n, stats),
          const SizedBox(height: 20),

          // 4. The Heatmap Grid
          _buildHeatmapGrid(context, c, l10n, matrix, selected, weekStart),
          const SizedBox(height: 16),

          // 5. Selected Day Inspector
          _buildDayInspector(c, l10n, selected),
          const SizedBox(height: 14),

          // 6. Legend at bottom
          _buildLegend(c, l10n),
        ],
      ),
    );
  }

  Widget _buildWeeksToggle(MeridianColors c, AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.surfaceHover,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.border.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildPill(c, 16, l10n.weeksOption16),
          const SizedBox(width: 2),
          _buildPill(c, 26, l10n.weeksOption26),
          const SizedBox(width: 2),
          _buildPill(c, 52, l10n.weeksOption52),
        ],
      ),
    );
  }

  Widget _buildPill(MeridianColors c, int count, String label) {
    final active = _weeksCount == count;
    return GestureDetector(
      onTap: () {
        if (_weeksCount != count) {
          setState(() {
            _weeksCount = count;
            _selectedDay = null;
          });
          WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToLatest());
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: active ? c.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            color: active ? c.primaryInk : c.textDim,
          ),
        ),
      ),
    );
  }

  Widget _buildStreakMotivBanner(
      MeridianColors c, AppLocalizations l10n, HeatmapStats stats) {
    final quote = stats.currentStreak >= 30
        ? l10n.streakMotivMaster
        : stats.currentStreak >= 7
            ? l10n.streakMotivWeek
            : stats.currentStreak >= 1
                ? l10n.streakMotivBuilding
                : l10n.streakMotivStart;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: stats.currentStreak > 0
            ? c.warning.withValues(alpha: 0.12)
            : c.surfaceHover,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: stats.currentStreak > 0
              ? c.warning.withValues(alpha: 0.35)
              : c.border.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        children: [
          Text(
            stats.currentStreak > 0 ? '🔥' : '🐺',
            style: const TextStyle(fontSize: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              quote,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: stats.currentStreak > 0 ? c.text : c.textDim,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricsRow(
      MeridianColors c, AppLocalizations l10n, HeatmapStats stats) {
    return Row(
      children: [
        Expanded(
          child: _buildMetricTile(
            c,
            icon: Icons.local_fire_department,
            iconColor: c.warning,
            value: '${stats.currentStreak}d',
            label: l10n.currentStreakLabel,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildMetricTile(
            c,
            icon: Icons.bolt,
            iconColor: c.primary,
            value: '${stats.longestStreak}d',
            label: l10n.longestStreakLabel,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildMetricTile(
            c,
            icon: Icons.event_available,
            iconColor: c.success,
            value: '${stats.activeDays}',
            label: l10n.activeDaysLabel,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildMetricTile(
            c,
            icon: Icons.percent,
            iconColor: c.textDim,
            value: '${stats.consistencyPct}%',
            label: l10n.consistencyRateLabel,
          ),
        ),
      ],
    );
  }

  Widget _buildMetricTile(
    MeridianColors c, {
    required IconData icon,
    required Color iconColor,
    required String value,
    required String label,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        color: c.surfaceHover,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.border.withValues(alpha: 0.5)),
      ),
      child: Column(
        children: [
          Icon(icon, color: iconColor, size: 16),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: c.text,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10, color: c.textFaint),
          ),
        ],
      ),
    );
  }

  Widget _buildHeatmapGrid(
    BuildContext context,
    MeridianColors c,
    AppLocalizations l10n,
    HeatmapMatrix matrix,
    HeatmapDay selected,
    int weekStart,
  ) {
    const cellSize = 13.0;
    const cellSpacing = 3.0;
    const colWidth = cellSize + cellSpacing;

    final weekdayNames = weekStart == 1
        ? [l10n.weekdayMon, l10n.weekdayTue, l10n.weekdayWed, l10n.weekdayThu, l10n.weekdayFri, l10n.weekdaySat, l10n.weekdaySun]
        : [l10n.weekdaySun, l10n.weekdayMon, l10n.weekdayTue, l10n.weekdayWed, l10n.weekdayThu, l10n.weekdayFri, l10n.weekdaySat];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Weekday labels column (Mon, Wed, Fri or Sun, Tue, Thu)
        Padding(
          padding: const EdgeInsets.only(top: 18), // below month labels
          child: Column(
            children: List.generate(7, (row) {
              final showLabel = row == 0 || row == 2 || row == 4;
              final shortName = weekdayNames[row].isNotEmpty
                  ? weekdayNames[row].substring(0, 1)
                  : '';
              return Container(
                height: cellSize,
                margin: const EdgeInsets.only(bottom: cellSpacing),
                alignment: Alignment.centerRight,
                child: showLabel
                    ? Text(
                        shortName,
                        style: TextStyle(fontSize: 9, color: c.textFaint),
                      )
                    : const SizedBox.shrink(),
              );
            }),
          ),
        ),
        const SizedBox(width: 6),

        // Scrollable Columns
        Expanded(
          child: SingleChildScrollView(
            controller: _scrollController,
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Month Labels Row
                SizedBox(
                  width: matrix.columns.length * colWidth,
                  height: 16,
                  child: Stack(
                    children: matrix.monthLabels.map((m) {
                      return Positioned(
                        left: m.columnIndex * colWidth,
                        child: Text(
                          m.label,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: c.textDim,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 2),

                // Grid of Columns
                Row(
                  children: matrix.columns.map((week) {
                    return Padding(
                      padding: const EdgeInsets.only(right: cellSpacing),
                      child: Column(
                        children: week.map((day) {
                          return _buildCell(c, day, selected);
                        }).toList(),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCell(MeridianColors c, HeatmapDay day, HeatmapDay selected) {
    const cellSize = 13.0;
    const cellSpacing = 3.0;

    final isSelected = day.dateKey == selected.dateKey;
    final color = _cellColor(c, day.level, day.isFuture);

    return GestureDetector(
      onTap: () {
        if (!day.isFuture) {
          setState(() => _selectedDay = day);
        }
      },
      child: Container(
        width: cellSize,
        height: cellSize,
        margin: const EdgeInsets.only(bottom: cellSpacing),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
          border: isSelected
              ? Border.all(color: c.text, width: 1.6)
              : day.isToday
                  ? Border.all(color: c.primary, width: 1.4)
                  : Border.all(
                      color: day.level == 0
                          ? c.border.withValues(alpha: 0.5)
                          : Colors.transparent,
                      width: 0.5,
                    ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: c.primary.withValues(alpha: 0.4),
                    blurRadius: 4,
                    spreadRadius: 1,
                  )
                ]
              : null,
        ),
      ),
    );
  }

  Color _cellColor(MeridianColors c, int level, bool isFuture) {
    if (isFuture) return c.surfaceHover.withValues(alpha: 0.3);
    switch (level) {
      case 1:
        return c.primary.withValues(alpha: 0.28);
      case 2:
        return c.primary.withValues(alpha: 0.52);
      case 3:
        return c.primary.withValues(alpha: 0.76);
      case 4:
        return c.primary;
      default:
        return c.surfaceHover;
    }
  }

  Widget _buildDayInspector(
      MeridianColors c, AppLocalizations l10n, HeatmapDay day) {
    final statusText = day.level == 4
        ? l10n.heatmapApexDay
        : day.level == 0
            ? l10n.heatmapDayOff
            : '${l10n.scoreLabel}: ${day.score}';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surfaceHover,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                fmtDate(day.date, l10n),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: c.text,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: day.level > 0
                      ? c.primary.withValues(alpha: 0.15)
                      : c.surface,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: day.level > 0 ? c.primary : c.textFaint,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              _buildChip(
                c,
                icon: Icons.check_circle_outline,
                label: l10n.tasksCompletedShort(day.completedTasks),
                active: day.completedTasks > 0,
              ),
              _buildChip(
                c,
                icon: Icons.access_time,
                label: l10n.focusMinutesShort(day.focusMinutes),
                active: day.focusMinutes > 0,
              ),
              _buildChip(
                c,
                icon: Icons.track_changes,
                label: l10n.habitsDoneShort(day.habitsDone),
                active: day.habitsDone > 0,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildChip(
    MeridianColors c, {
    required IconData icon,
    required String label,
    required bool active,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 13,
          color: active ? c.success : c.textFaint,
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: active ? FontWeight.w500 : FontWeight.w400,
            color: active ? c.text : c.textFaint,
          ),
        ),
      ],
    );
  }

  Widget _buildLegend(MeridianColors c, AppLocalizations l10n) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(
          l10n.heatmapLegendLess,
          style: TextStyle(fontSize: 10, color: c.textFaint),
        ),
        const SizedBox(width: 6),
        for (var lvl = 0; lvl <= 4; lvl++) ...[
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: _cellColor(c, lvl, false),
              borderRadius: BorderRadius.circular(2),
              border: Border.all(
                color: lvl == 0
                    ? c.border.withValues(alpha: 0.5)
                    : Colors.transparent,
                width: 0.5,
              ),
            ),
          ),
          if (lvl < 4) const SizedBox(width: 3),
        ],
        const SizedBox(width: 6),
        Text(
          l10n.heatmapLegendMore,
          style: TextStyle(fontSize: 10, color: c.textFaint),
        ),
      ],
    );
  }
}
