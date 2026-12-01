import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../l10n/app_localizations.dart';
import '../models/domain.dart';
import '../store/habit_math.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import '../widgets/habits/habit_calendar_sheet.dart';
import '../widgets/habits/habit_dates.dart';
import '../widgets/habits/habit_modal.dart';
import '../widgets/shared/buttons.dart';
import '../widgets/shared/confirm_dialog.dart';
import '../widgets/shared/empty_state.dart';
import '../widgets/shared/tab_scope.dart';

/// Ported from HabitsScreen.tsx. Single-column card list on mobile instead
/// of the desktop's auto-fill grid (min 260px) — a phone width only ever
/// fits one card per row anyway, so the grid collapses naturally.
class HabitsScreen extends StatelessWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final themeController = context.watch<ThemeController>();
    final c = themeController.colors;
    final isPink = themeController.appThemeMode == AppThemeMode.pinkPurple;
    final habitsMascot = isPink
        ? 'assets/illustrations/mascot_habits_luna.webp'
        : 'assets/illustrations/mascot_habits_alex.webp';
    final store = watchActiveStore(context);
    final habits = store.habits;
    final activeHabits = habits.where((h) => !h.paused).toList();
    final pausedHabits = habits.where((h) => h.paused).toList();
    final todayKey = dayKey(DateTime.now());
    final l10n = AppLocalizations.of(context)!;

    void requestDelete(HabitWithStats h) {
      showMrdConfirm(
        context,
        title: l10n.habitDeleteTitle,
        description: h.streak > 0
            ? l10n.habitDeleteDescStreak(h.name, h.streak)
            : l10n.habitDeleteDescHistory(h.name),
        confirmLabel: l10n.deleteLabel,
        onConfirm: () => store.deleteHabit(h.id),
      );
    }

    // Shared by the active and the paused list (it used to be copied into
    // both). Name, icon, colour, reminder and the duration goal come from the
    // modal; the id, logs and creation date are never touched by an edit.
    void editHabit(HabitWithStats h) {
      showHabitModal(
        context,
        habit: h.habit,
        onSave: (data) => store.updateHabit(
            h.id,
            (habit) => habit.copyWith(
                name: data.name,
                emoji: data.emoji,
                color: data.color,
                reminderTime: data.reminderTime,
                goalStart: data.goalStart,
                goalDays: data.goalDays)),
        onDelete: () {
          Navigator.of(context).pop();
          requestDelete(h);
        },
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton(
        onPressed: () => showHabitModal(context, onSave: store.addHabit),
        backgroundColor: c.primary,
        foregroundColor: c.primaryInk,
        child: const Icon(Icons.add),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
        children: [
          Text(l10n.habitsTitle,
              style: TextStyle(
                  fontSize: 24, fontWeight: FontWeight.w600, color: c.text)),
          const SizedBox(height: 4),
          Text(l10n.habitsSubtitle,
              style: TextStyle(fontSize: 13, color: c.textDim)),
          const SizedBox(height: 20),
          if (habits.isEmpty)
            EmptyState(
              title: l10n.habitsEmptyTitle,
              subtitle: l10n.habitsEmptySubtitle,
              actionLabel: l10n.addHabitButton,
              onAction: () => showHabitModal(context, onSave: store.addHabit),
              icon: Icons.local_fire_department,
              // Habits mascot (Alex for classic, Luna for pink).
              illustration: habitsMascot,
              // Both mascots are wide, detailed scenes (calendar, clock,
              // target...), so they get a bit more room than the old art.
              illustrationHeight: 220,
            )
          else
            ...activeHabits.map((h) => Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: _HabitCard(
                    habit: h,
                    doneToday: h.logs[todayKey] == true,
                    onToggle: () => store.toggleHabitToday(h.id),
                    onPauseToggle: () => store.toggleHabitPaused(h.id),
                    onEdit: () => editHabit(h),
                    onOpenCalendar: () =>
                        showHabitCalendar(context, habitId: h.id),
                    onDelete: () => requestDelete(h),
                  ),
                )),
          if (pausedHabits.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(l10n.pausedHabitsTitle,
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w600, color: c.textFaint)),
            const SizedBox(height: 12),
            ...pausedHabits.map((h) => Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Opacity(
                    opacity: 0.6,
                    child: _HabitCard(
                      habit: h,
                      doneToday: h.logs[todayKey] == true,
                      onToggle: () => store.toggleHabitToday(h.id),
                      onPauseToggle: () => store.toggleHabitPaused(h.id),
                      onEdit: () => editHabit(h),
                      onOpenCalendar: () =>
                          showHabitCalendar(context, habitId: h.id),
                      onDelete: () => requestDelete(h),
                    ),
                  ),
                )),
          ],
        ],
      ),
    );
  }
}

class _HabitCard extends StatelessWidget {
  final HabitWithStats habit;
  final bool doneToday;
  final VoidCallback onToggle;
  final VoidCallback onPauseToggle;
  final VoidCallback onEdit;
  final VoidCallback onOpenCalendar;
  final VoidCallback onDelete;

  const _HabitCard({
    required this.habit,
    required this.doneToday,
    required this.onToggle,
    required this.onPauseToggle,
    required this.onEdit,
    required this.onOpenCalendar,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final l10n = AppLocalizations.of(context)!;
    final color = hexToColor(habit.color);
    final goal = habitGoalProgress(habit.habit, DateTime.now());
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
          border: Border.all(color: c.border),
          borderRadius: BorderRadius.circular(16),
          color: c.surface),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10)),
                child: Text(habit.emoji, style: const TextStyle(fontSize: 18)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(habit.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: c.text)),
                    Text(l10n.dailyLabel,
                        style: TextStyle(fontSize: 11, color: c.textFaint)),
                  ],
                ),
              ),
              MrdIconOnlyButton(
                  onTap: onEdit,
                  icon: Icons.edit_outlined,
                  label: l10n.editLabel,
                  size: 13),
              const SizedBox(width: 8), // UI FIX (audit report #8): see MrdIconOnlyButton's own comment — keeps expanded tap targets from overlapping.
              MrdIconOnlyButton(
                  onTap: onPauseToggle,
                  icon: habit.paused
                      ? Icons.play_circle_outline
                      : Icons.pause_circle_outline,
                  label: habit.paused
                      ? l10n.resumeButtonLabel
                      : l10n.pauseHabitLabel,
                  size: 13),
              const SizedBox(width: 8),
              MrdIconOnlyButton(
                  onTap: onDelete,
                  icon: Icons.delete_outline,
                  label: l10n.deleteLabel,
                  size: 13,
                  danger: true),
            ],
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
                child: _MiniStat(
                    icon: Icons.local_fire_department,
                    value: '${habit.streak}',
                    label: l10n.streakLabel,
                    color: habit.streak > 0 ? c.warning : null)),
            const SizedBox(width: 8),
            Expanded(
                child: _MiniStat(
                    icon: Icons.emoji_events_outlined,
                    value: '${habit.best}',
                    label: l10n.bestLabel)),
            const SizedBox(width: 8),
            Expanded(
                child: _MiniStat(
                    icon: Icons.percent,
                    value: '${habit.completionRate}%',
                    label: l10n.day30Label)),
          ]),
          if (goal != null) ...[
            const SizedBox(height: 14),
            _GoalProgress(progress: goal, color: color),
          ],
          const SizedBox(height: 14),
          _HabitHeatmap(habit: habit, color: color, onTap: onOpenCalendar),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: onToggle,
            style: OutlinedButton.styleFrom(
              foregroundColor: doneToday ? c.success : c.textDim,
              side: BorderSide(color: doneToday ? c.success : c.border),
              backgroundColor: doneToday
                  ? c.success.withValues(alpha: 0.14)
                  : Colors.transparent,
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            icon: const Icon(Icons.check, size: 14),
            label: Text(
                doneToday ? l10n.doneTodayLabel : l10n.markDoneTodayLabel,
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color? color;
  const _MiniStat(
      {required this.icon,
      required this.value,
      required this.label,
      this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
          color: c.bgElevated, borderRadius: BorderRadius.circular(10)),
      child: Column(children: [
        Icon(icon, size: 13, color: color ?? c.textFaint),
        const SizedBox(height: 3),
        Text(value,
            style: TextStyle(
                fontSize: 15, fontWeight: FontWeight.w600, color: c.text)),
        Text(label,
            style:
                TextStyle(fontSize: 9, color: c.textFaint, letterSpacing: 0.4)),
      ]),
    );
  }
}

/// Duration goal on the card: "Day 34 of 90" with a thin progress bar and the
/// end date; before the start date it says when it starts, and once the
/// period is over it becomes a "Goal reached" badge. The habit itself carries
/// on either way — nothing is paused, hidden or deleted when a goal ends.
class _GoalProgress extends StatelessWidget {
  final HabitGoalProgress progress;
  final Color color;
  const _GoalProgress({required this.progress, required this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final l10n = AppLocalizations.of(context)!;
    final reached = progress.phase == HabitGoalPhase.reached;
    final barColor = reached ? c.success : color;

    final String endText;
    if (progress.phase == HabitGoalPhase.notStarted) {
      endText = l10n.habitGoalDaysOption(progress.totalDays);
    } else if (reached) {
      endText =
          '${fmtHabitDate(progress.start, l10n)} – ${fmtHabitDate(progress.end, l10n)}';
    } else {
      endText = l10n.habitGoalEndsOn(fmtHabitDate(progress.end, l10n));
    }

    final String startText;
    if (progress.phase == HabitGoalPhase.notStarted) {
      startText = l10n.habitGoalStartsOn(fmtHabitDate(progress.start, l10n));
    } else if (reached) {
      startText = l10n.habitGoalReached;
    } else {
      startText =
          l10n.habitGoalDayOf(progress.dayNumber, progress.totalDays);
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
          color: c.bgElevated, borderRadius: BorderRadius.circular(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(reached ? Icons.check_circle : Icons.flag_outlined,
                  size: 14, color: reached ? c.success : c.textDim),
              const SizedBox(width: 6),
              Expanded(
                child: Text(startText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: reached ? c.successText : c.text)),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(endText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: c.textFaint)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: progress.fraction,
              minHeight: 5,
              backgroundColor: c.border,
              color: barColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// 30-day heatmap: 10 columns, the oldest day first, ending today. Each
/// square shows what really happened that day:
///  * done: the habit's colour (the opacity still ramps toward today, the
///    original "streak momentum" look);
///  * missed (from the creation day up to yesterday, no log): the same filled
///    square in red with a white ✕ — told apart by shape too, not just colour;
///  * today, not done yet: an empty outlined square ("still time");
///  * before the habit was created: not drawn at all — a 4-day-old habit shows
///    4 squares, and the left label becomes its start date.
/// Tapping anywhere on it opens the monthly calendar, where days can be fixed.
class _HabitHeatmap extends StatelessWidget {
  final HabitWithStats habit;
  final Color color;
  final VoidCallback onTap;
  const _HabitHeatmap(
      {required this.habit, required this.color, required this.onTap});

  static const int _days = 30;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final l10n = AppLocalizations.of(context)!;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final days = [
      for (var i = 0; i < _days; i++) addDays(today, -(_days - 1 - i)),
    ];
    final states = [
      for (final d in days)
        habitDayState(
            logs: habit.logs,
            createdDate: habit.habit.createdDate,
            day: d,
            today: today),
    ];
    // Skip the days before the habit existed (today is never one of them).
    var firstVisible = 0;
    while (firstVisible < _days - 1 &&
        states[firstVisible] == HabitDayState.beforeStart) {
      firstVisible++;
    }
    final visibleCount = _days - firstVisible;

    final String startLabel;
    if (visibleCount == 1) {
      startLabel = '';
    } else if (firstVisible > 0) {
      startLabel = fmtHabitDate(days[firstVisible], l10n);
    } else {
      startLabel = l10n.daysAgo30Label;
    }

    return Semantics(
      button: true,
      label: l10n.habitCalendarOpenLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Column(
          children: [
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: visibleCount,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 10, crossAxisSpacing: 4, mainAxisSpacing: 4),
              itemBuilder: (context, j) {
                final i = firstVisible + j;
                final state = states[i];
                final ramp = i / _days;
                if (state == HabitDayState.done) {
                  return Container(
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.55 + ramp * 0.45),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  );
                }
                if (state == HabitDayState.missed) {
                  return Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      // A slightly higher floor than "done" so the white ✕
                      // stays readable on the oldest squares.
                      color: c.danger.withValues(alpha: 0.7 + ramp * 0.3),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Icon(Icons.close, size: 12, color: Colors.white),
                  );
                }
                if (state == HabitDayState.open) {
                  return Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: color, width: 1.5),
                    ),
                  );
                }
                return Container(
                  decoration: BoxDecoration(
                    color: c.border.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(4),
                  ),
                );
              },
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(startLabel,
                    style: TextStyle(fontSize: 9.5, color: c.textFaint)),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.calendar_month_outlined,
                        size: 12, color: c.textFaint),
                    const SizedBox(width: 4),
                    Text(l10n.todayWord,
                        style: TextStyle(fontSize: 9.5, color: c.textFaint)),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
