import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../l10n/app_localizations.dart';
import '../store/habit_math.dart';
import '../store/meridian_store.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import '../analysis/analytics_charts.dart';
import '../analysis/delay_analysis.dart';
import '../analysis/habit_analysis.dart';
import '../analysis/pattern_analysis.dart';
import '../analysis/insights_analysis.dart';
import '../widgets/shared/buttons.dart';
import '../widgets/shared/empty_state.dart';
import '../widgets/shared/stat_card.dart';

enum _Range { today, week, month }

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  _Range _range = _Range.week;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final store = context.watch<MeridianStore>();
    final tasks = store.tasks;
    final history = store.history;
    final habits = store.habits;
    final l10n = AppLocalizations.of(context)!;

    // "This week" is the LAST 7 DAYS, today included: on a Tuesday that is
    // Tue, Mon, Sun, Sat, Fri, Thu, Wed. It is not the calendar week, so it
    // does not depend on the "Week starts on" setting (which now only sets the
    // first column of the habit calendar), and it is the same window the
    // Habits screen already uses for its weekly percentage.
    const weekWindowLength = 7;

    final slice = _range == _Range.today
        ? history.sublist(history.length - 1)
        : _range == _Range.week
            ? history.sublist(history.length - weekWindowLength)
            : history.sublist(history.length - 28);

    final totalTasks = slice.fold<int>(0, (s, d) => s + d.totalTasks);
    final completed = slice.fold<int>(0, (s, d) => s + d.completed);
    final skippedTasks = slice.fold<int>(0, (s, d) => s + d.skipped);
    final focusMinutes = slice.fold<int>(0, (s, d) => s + d.focusMinutes);
    final completionRate =
        totalTasks > 0 ? ((completed / totalTasks) * 100).round() : 0;
    final avgSession = completed > 0 ? (focusMinutes / completed).round() : 0;

    // FIX (GHADI_DEVELOPMENT.md, "Notes / Discrepancies Found", #4): the
    // "Productivity score" stat card used to always show *today's* score
    // (`store.stats.productivityScore`, a today-only DayStats field),
    // regardless of the Today/Week/Month toggle above it — so switching
    // to Week or Month changed every other number on the screen except
    // this one. Recomputed here from the same `slice` as everything else,
    // using the same weighted formula as `_computeStats` (70% completion
    // of actionable tasks + 30% focus-time-vs-target), with the 240
    // min/day target scaled by how many days are actually in the range so
    // Week/Month aren't unfairly held to a single day's target.
    final actionableTasks = totalTasks - skippedTasks;
    final focusTarget = 240 * (slice.isEmpty ? 1 : slice.length);
    final productivityScore = actionableTasks > 0
        ? clampInt(
            (((completed / actionableTasks) * 70) +
                    ((focusMinutes / focusTarget).clamp(0, 1) * 30))
                .round(),
            0,
            100,
          )
        : 0;

    // Range-aware date window, reused below for the category chart and for
    // Feature 1's "planned vs actual time" — the exact same days `slice`
    // itself covers, so every number on this screen agrees on what
    // "this week" (the last 7 days) / "this month" means.
    final rangeDayKeys = slice.map((d) => d.date).toSet();
    final rangeLabel = _range == _Range.today
        ? l10n.todayWord
        : _range == _Range.week
            ? l10n.thisWeekSoFarLabel
            : l10n.last28DaysLabel;
    final plannedMinutes = tasks
        .where((t) => rangeDayKeys.contains(t.taskDate))
        .fold<int>(0, (s, t) => s + t.duration);

    // --- FEATURE 1: Advanced Productivity Calculation ---
    // Today is a progress figure: how many habits are done so far today.
    // Week and Month are consistency figures and follow the same rules as the
    // Habits screen (habitRateForRange): days before a habit existed don't
    // count, and an unfinished today is neither a hit nor a miss, so a perfect
    // habit reads 100% all day. Pooled over all habits and over the same window
    // as `slice` above (the last 7 / 28 days), so this
    // number agrees with the per-habit percentages.
    int habitConsistency = 0;
    if (habits.isNotEmpty) {
      final now = DateTime.now();
      if (_range == _Range.today) {
        final todayKey = dayKey(now);
        final doneToday = habits.where((h) => h.logs[todayKey] == true).length;
        habitConsistency = ((doneToday / habits.length) * 100).round();
      } else {
        final windowDays = _range == _Range.week ? weekWindowLength : 28;
        habitConsistency = pooledHabitRate(
          habits: habits.map((h) => h.habit),
          today: now,
          from: addDays(now, -(windowDays - 1)),
          to: now,
        ).percent;
      }
    }
    // ----------------------------------------------------

    // FIX (GHADI_DEVELOPMENT.md, "Notes / Discrepancies Found", #4):
    // "Category distribution" used to always aggregate every task ever
    // created, completely ignoring the Today/Week/Month toggle. Now
    // scoped to `rangeDayKeys`, the same window the rest of the screen
    // uses — switching the toggle actually changes what this chart shows.
    final rangeTasks =
        tasks.where((t) => rangeDayKeys.contains(t.taskDate)).toList();
    final counts = <String, int>{};
    for (final t in rangeTasks) {
      counts[t.category.name] = (counts[t.category.name] ?? 0) + 1;
    }
    final total = rangeTasks.isEmpty ? 1 : rangeTasks.length;
    final categoryDist = kCategories.entries
        .map((e) => CategoryDatum(
              id: e.key.name,
              label: categoryLabel(context, e.key),
              color: e.value.color,
              count: counts[e.key.name] ?? 0,
              pct: (((counts[e.key.name] ?? 0) / total) * 100).round(),
            ))
        .where((d) => d.count > 0)
        .toList();

    // Brand-new install: nothing planned, no habits, no focus time yet.
    // A screen of zeros and empty charts says nothing, so show one clear
    // message instead (as soon as any data exists the full screen returns).
    final noDataYet = tasks.isEmpty &&
        habits.isEmpty &&
        history.every((d) => d.focusMinutes == 0);
    if (noDataYet) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
        children: [
          Text(l10n.analyticsSubtitle,
              style: TextStyle(fontSize: 13, color: c.textDim)),
          const SizedBox(height: 24),
          EmptyState(
            icon: Icons.insert_chart_outlined,
            // Alex presenting a chart with two colleagues.
            illustration: 'assets/illustrations/mascot_analytics.webp',
            illustrationHeight: 200,
            title: l10n.analyticsEmptyTitle,
            subtitle: l10n.analyticsEmptySubtitle,
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      children: [
        Text(l10n.analyticsSubtitle,
            style: TextStyle(fontSize: 13, color: c.textDim)),
        const SizedBox(height: 16),
        Row(children: [
          MrdPill(
              active: _range == _Range.today,
              onTap: () => setState(() => _range = _Range.today),
              label: l10n.todayWord),
          const SizedBox(width: 8),
          MrdPill(
              active: _range == _Range.week,
              onTap: () => setState(() => _range = _Range.week),
              label: l10n.thisWeekFilter),
          const SizedBox(width: 8),
          MrdPill(
              active: _range == _Range.month,
              onTap: () => setState(() => _range = _Range.month),
              label: l10n.thisMonthFilter),
        ]),
        const SizedBox(height: 18),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 1.5,
          children: [
            StatCard(
                label: l10n.productivityScoreLabel,
                value: '$productivityScore',
                icon: Icons.flash_on),
            StatCard(
                label: l10n.focusTimeLabel,
                value: '${focusMinutes ~/ 60}h ${focusMinutes % 60}m',
                icon: Icons.local_fire_department),
            StatCard(
                label: l10n.completionRateLabel,
                value: '$completionRate%',
                icon: Icons.percent),
            StatCard(
                label: l10n.avgSessionLabel,
                value: '${avgSession}m',
                icon: Icons.access_time),
          ],
        ),
        const SizedBox(height: 20),

        // --- FEATURE 1: Execution & Consistency Card ---
        ChartCard(
          title: l10n.executionConsistencyTitle,
          subtitle: l10n.executionConsistencySubtitle,
          child: AdvancedProgressOverview(
            completed: completed,
            total: totalTasks,
            habitConsistency: habitConsistency,
            hasHabits: habits.isNotEmpty,
            plannedMinutes: plannedMinutes,
            actualMinutes: focusMinutes,
          ),
        ),
        const SizedBox(height: 16),
        // ------------------------------------------------

        // --- FEATURE 2: Task Delay Analysis ---
        DelayAnalysisCard(rangeDayKeys: rangeDayKeys, rangeLabel: rangeLabel),
        const SizedBox(height: 16),
        // --------------------------------------

        // --- FEATURE 3: Habit Commitment Analysis ---
        HabitCommitmentCard(
            useWeeklyView: _range != _Range.month, rangeLabel: rangeLabel),
        const SizedBox(height: 16),
        // --------------------------------------------

        // --- FEATURE 4: Productivity Pattern Analysis ---
        ProductivityPatternCard(rangeDayKeys: rangeDayKeys, rangeLabel: rangeLabel),
        const SizedBox(height: 16),
        // ----------------------------------------------

        // --- FEATURE 5: Productivity Insights ---
        const ProductivityInsightsCard(),
        const SizedBox(height: 16),
        // -----------------------------------------

        ChartCard(
          title: l10n.focusTimeTrendTitle,
          subtitle: _range == _Range.today
              ? l10n.todaysFocusBySession
              : l10n.minutesPerDayLabel(_range == _Range.week ? l10n.thisWeekSoFarLabel : l10n.last28DaysLabel),
          child: _range == _Range.today
              ? TodayFocusBreakdown(minutes: focusMinutes)
              : FocusAreaChart(data: slice),
        ),
        const SizedBox(height: 16),
        ChartCard(
            title: l10n.categoryDistributionTitle,
            subtitle: l10n.categoryBreakdownRangeLabel(rangeLabel),
            child: DonutChart(data: categoryDist)),
        const SizedBox(height: 16),
        ChartCard(
            title: l10n.completedVsSkippedTitle,
            subtitle: l10n.dailyBreakdownLabel,
            child: CompletionBarChart(data: slice)),
        const SizedBox(height: 16),
        ChartCard(
            title: l10n.thisWeekFilter,
            subtitle: l10n.habitCompletionLabel,
            child: WeeklyHabitStrip(habits: habits)),
      ],
    );
  }
}
