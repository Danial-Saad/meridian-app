import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../l10n/app_localizations.dart';
import '../models/domain.dart';
import '../store/meridian_store.dart';
import '../theme/app_theme.dart';
import '../theme/surfaces.dart';
import '../utils/format_utils.dart';
import '../utils/link_utils.dart';
import '../widgets/dashboard/day_ring.dart';
import '../widgets/habits/habit_modal.dart';
import '../widgets/shared/empty_state.dart';
import '../widgets/shared/field_label.dart';
import '../widgets/shared/mrd_bidi_text_field.dart';
import '../widgets/shared/mrd_checkbox.dart';
import '../widgets/share/victory_share_sheet.dart';
import '../widgets/shared/soft_card.dart';
import '../widgets/shared/tab_scope.dart';

class DashboardScreen extends StatefulWidget {
  final VoidCallback onGoPlanner;
  final void Function(String taskId) onGoFocus;
  final VoidCallback onNew;
  final VoidCallback onOpenReview;
  final VoidCallback onGoHabits;
  final VoidCallback onGoAnalytics;

  const DashboardScreen({
    super.key,
    required this.onGoPlanner,
    required this.onGoFocus,
    required this.onNew,
    required this.onOpenReview,
    required this.onGoHabits,
    required this.onGoAnalytics,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    // BUG FIX: the greeting ("Good morning"/"afternoon"/"evening"), the
    // date/time header, and the evening-only Day Review button were all
    // derived from a DateTime.now() captured once per build. If someone
    // left the dashboard open across a boundary — most commonly the 6pm
    // "evening" cutoff — none of it would update until something else
    // happened to trigger a rebuild (a task toggle, a tab switch). A
    // once-a-minute timer keeps it live without needing per-second
    // precision anywhere on this screen.
    _clockTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeController = context.watch<ThemeController>();
    final c = themeController.colors;
    final isPink = themeController.appThemeMode == AppThemeMode.pinkPurple;
    final taskMascot = isPink
        ? 'assets/illustrations/mascot_tasks_luna.webp'
        : 'assets/illustrations/mascot_tasks_alex.webp';
    final store = watchActiveStore(context);
    final now = DateTime.now();
    final stats = store.stats;
    final settings = store.settings;
    final l10n = AppLocalizations.of(context)!;

    // store.history is always exactly 28 entries, oldest -> newest, with
    // the last entry being today — so index 26 (length - 2) is yesterday.
    // Used only for the small trend indicators on the stat cards below;
    // the headline numbers themselves still come straight from `stats`.
    final yesterday = store.history[store.history.length - 2];
    final focusDelta = stats.focusMinutes - yesterday.focusMinutes;
    final scoreDelta = stats.productivityScore - _historyDayScore(yesterday);

    final upcoming = store.todaysTasks
        .where((t) =>
            t.status != TaskStatus.completed && t.status != TaskStatus.skipped)
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final upcomingTop = upcoming.take(4).toList();

    // Priority order instead of raw storage order: habits not yet done
    // today surface first (most useful thing to act on right now), and
    // among those, the ones with the longest active streak come first —
    // those are exactly the ones with the most to lose if today gets
    // skipped. Habits already checked off today sink toward the bottom
    // (and past the fold into "+N more" first, if there's overflow),
    // since there's nothing left to do on them right now.
    final todayKey = dayKey(now);
    final sortedHabits = store.habits.where((h) => !h.paused).toList()
      ..sort((a, b) {
        final aDone = a.logs[todayKey] == true;
        final bDone = b.logs[todayKey] == true;
        if (aDone != bDone) return aDone ? 1 : -1;
        if (!aDone) return b.streak.compareTo(a.streak);
        return 0;
      });
    final habitsOverflow = sortedHabits.length > 4;
    final habitsToday =
        sortedHabits.take(habitsOverflow ? 3 : 4).toList();
    // Before 5am it is still "last night" for the person awake: greet with
    // "Good night" (not "Good morning") and use the evening subtitle.
    final isNight = now.hour < 5;
    final isEveningish = now.hour >= 18 || isNight;
    final userName = settings.userName?.trim();
    final hasName = userName != null && userName.isNotEmpty;
    final greeting = isNight
        ? (hasName ? l10n.greetingNightNamed(userName) : l10n.greetingNight)
        : now.hour < 12
        ? (hasName ? l10n.greetingMorningNamed(userName) : l10n.greetingMorning)
        : now.hour < 18
            ? (hasName
                ? l10n.greetingAfternoonNamed(userName)
                : l10n.greetingAfternoon)
            : (hasName
                ? l10n.greetingEveningNamed(userName)
                : l10n.greetingEvening);

    // Calmer rhythm: wider side margins and bigger gaps between sections, so
    // the page reads as a few clear blocks instead of one dense column.
    const sectionGap = 28.0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
      children: [
        Text('${fmtDate(now, l10n)} · ${fmtClock(now, l10n, settings.timeFormat24)}',
            style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.3,
                color: c.textFaint)),
        const SizedBox(height: 8),
        Text(greeting,
            style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w600,
                height: 1.25,
                color: c.text)),
        const SizedBox(height: 6),
        Text(isEveningish ? l10n.dashboardSubtitleEvening : l10n.dashboardSubtitleDay,
            style: TextStyle(fontSize: 14.5, height: 1.4, color: c.textDim)),
        if (!hasName && !settings.nameBannerDismissed) ...[
          const SizedBox(height: 14),
          _NameBanner(
            c: c,
            onAdd: () => _showQuickNameDialog(context, store),
            onDismiss: () => store
                .updateSettings((s) => s.copyWith(nameBannerDismissed: true)),
          ),
        ],
        const SizedBox(height: 20),
        Row(children: [
          Expanded(
            child: ElevatedButton.icon(
              onPressed: widget.onNew,
              style: ElevatedButton.styleFrom(
                backgroundColor: c.primary,
                foregroundColor: c.primaryInk,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(Icons.add, size: 18),
              label: Text(l10n.newTaskModalTitle,
                  style:
                      const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
            ),
          ),
          if (isEveningish) ...[
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: widget.onOpenReview,
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.primaryText,
                  side: BorderSide(color: c.primaryText.withValues(alpha: 0.5)),
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                icon: const Icon(Icons.calendar_today, size: 15),
                label: Text(l10n.dayReviewButton,
                    style:
                        const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ]),
        const SizedBox(height: 22),
        MeridianDayRingCard(
          tasks: store.todaysTasks,
          stats: stats,
          customCategories: settings.customCategories,
        ),
        const SizedBox(height: 14),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
              child: _TodayStat(
                  accent: c.warning,
                  accentInk: c.warningText,
                  label: l10n.focusTimeLabel,
                  value:
                      '${stats.focusMinutes ~/ 60}h ${stats.focusMinutes % 60}m',
                  icon: Icons.local_fire_department,
                  onTap: widget.onGoAnalytics,
                  // No comparison line until today has something to compare.
                  trendText: stats.focusMinutes == 0
                      ? null
                      : l10n.trendVsYesterday('${_signed(focusDelta)}m'),
                  // Neutral (grey) until today has any value: comparing a
                  // day that has barely started with all of yesterday
                  // would show a red "down" arrow every morning.
                  trendUp: (stats.focusMinutes == 0 || focusDelta == 0)
                      ? null
                      : focusDelta > 0)),
          const SizedBox(width: 14),
          Expanded(
              child: _TodayStat(
                  accent: c.primary,
                  accentInk: c.primaryText,
                  label: l10n.scoreLabel,
                  value: '${stats.productivityScore}',
                  icon: Icons.trending_up,
                  onTap: widget.onGoAnalytics,
                  trendText: stats.productivityScore == 0
                      ? null
                      : l10n.trendVsYesterday(_signed(scoreDelta)),
                  trendUp: (stats.productivityScore == 0 || scoreDelta == 0)
                      ? null
                      : scoreDelta > 0)),
        ]),
        ),
        // Something to be proud of (a task done or some focus time): offer the
        // shareable "victory card". In the evening it is the loud button, the
        // natural moment to show off the day; earlier it stays tonal.
        if (stats.completed > 0 || stats.focusMinutes > 0) ...[
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => showVictoryShareSheet(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: isEveningish ? c.primary : c.primaryBg,
                foregroundColor: isEveningish ? c.primaryInk : c.primaryText,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(Icons.ios_share, size: 16),
              label: Text(l10n.victoryShareButton,
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
        const SizedBox(height: sectionGap),
        if (stats.nextTask != null)
          _NextTaskCard(
              task: stats.nextTask!, settings: settings, onGoFocus: widget.onGoFocus)
        else
          EmptyState(
              icon: Icons.event_available_outlined,
              // Two different situations share this card:
              //  - nothing was planned today (total == 0)  -> "nothing planned" art
              //  - everything planned is done/skipped      -> Alex's thumbs up
              // The first deliberately reuses the Tasks screen's empty-state
              // picture; a dedicated "empty day" SVG can replace the path
              // below without touching anything else.
              illustration: stats.total == 0
                  ? 'assets/illustrations/empty_tasks.svg'
                  : taskMascot,
              illustrationHeight: stats.total == 0 ? 170 : 220,
              title: l10n.dashboardClearTitle,
              subtitle: l10n.dashboardClearSubtitle,
              actionLabel: l10n.createTaskButton,
              onAction: widget.onNew),
        // The schedule list only exists while something is still pending.
        // With nothing pending the card above ("Your day is clear" / all
        // done) already says so — a second "Nothing left on today's
        // schedule" line underneath repeated the same message.
        if (upcoming.isNotEmpty) ...[
          const SizedBox(height: sectionGap),
          _SectionHeader(
              title: l10n.todaysScheduleTitle,
              actionLabel: l10n.openPlannerButton,
              onAction: widget.onGoPlanner,
              c: c),
          ...upcomingTop.map((t) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _MiniTaskRow(
                    task: t,
                    settings: settings,
                    onToggle: () => store.toggleTaskComplete(t.id)),
              )),
          // Was previously silently truncated to 4 with no way to know
          // more existed. Only the count beyond what's already visible
          // here — not the full upcoming count — so it reads as "N more
          // beyond what you're looking at", not a duplicate total.
          if (upcoming.length > upcomingTop.length)
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 4),
              child: InkWell(
                onTap: widget.onGoPlanner,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                      l10n.moreItemsLabel(upcoming.length - upcomingTop.length),
                      style: TextStyle(
                          fontSize: 12.5,
                          color: c.textFaint,
                          fontWeight: FontWeight.w600)),
                ),
              ),
            ),
        ],
        const SizedBox(height: sectionGap),
        _SectionHeader(
            title: l10n.habitsTitle,
            actionLabel: l10n.viewAllLabel,
            onAction: widget.onGoHabits,
            c: c),
        if (habitsToday.isEmpty)
          EmptyState(
            // Compact card here: the Habits tab has the full illustration,
            // and two big pictures on one scrolling page push the main
            // content far below the fold.
            icon: Icons.local_fire_department_outlined,
            title: l10n.habitsEmptyTitle,
            subtitle: l10n.habitsEmptySubtitle,
            actionLabel: l10n.addHabitButton,
            onAction: () =>
                showHabitModal(context, onSave: store.addHabit),
          )
        else
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.4,
            children: [
              ...habitsToday.map((h) => _MiniHabitCard(
                    habit: h,
                    onTap: () => store.toggleHabitToday(h.id),
                  )),
              // Keeps a clean 2x2 grid (3 real cards + this one) instead
              // of silently hiding habits past the 4th with no trace, or
              // spilling into a lopsided 5-item grid.
              if (habitsOverflow)
                _MoreHabitsCard(
                  count: sortedHabits.length - habitsToday.length,
                  onTap: widget.onGoHabits,
                ),
            ],
          ),
      ],
    );
  }
}

/// One headline number on the Today screen: an icon chip tinted with the
/// stat's own colour, the value, its label and (optionally) the change since
/// yesterday. Own widget (not the shared StatCard) so the Analytics grid,
/// which has a fixed card height, keeps its compact card.
class _TodayStat extends StatelessWidget {
  final Color accent;
  final Color accentInk;
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onTap;
  final String? trendText;
  final bool? trendUp; // true: up/green, false: down/red, null: neutral

  const _TodayStat({
    required this.accent,
    required this.accentInk,
    required this.label,
    required this.value,
    required this.icon,
    this.onTap,
    this.trendText,
    this.trendUp,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final trendColor =
        trendUp == null ? c.textFaint : (trendUp! ? c.successText : c.dangerText);
    return SoftCard(
      radius: 22,
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: c.tint(accent),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 19, color: accentInk),
          ),
          const SizedBox(height: 14),
          Text(value,
              style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                  color: c.text)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 12.5, color: c.textDim)),
          if (trendText != null) ...[
            const SizedBox(height: 8),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(
                  trendUp == null
                      ? Icons.remove
                      : (trendUp! ? Icons.arrow_upward : Icons.arrow_downward),
                  size: 12,
                  color: trendColor),
              const SizedBox(width: 3),
              Flexible(
                child: Text(trendText!,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 11.5,
                        color: trendColor,
                        fontWeight: FontWeight.w600)),
              ),
            ]),
          ],
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final MeridianColors c;
  const _SectionHeader(
      {required this.title, this.actionLabel, this.onAction, required this.c});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title,
              style: TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w600, color: c.text)),
          if (actionLabel != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                  foregroundColor: c.primaryText,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 4)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(actionLabel!,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(width: 4),
                const Icon(Icons.arrow_forward, size: 14),
              ]),
            ),
        ],
      ),
    );
  }
}

class _NextTaskCard extends StatelessWidget {
  final Task task;
  final UserSettings settings;
  final void Function(String taskId) onGoFocus;
  const _NextTaskCard(
      {required this.task, required this.settings, required this.onGoFocus});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final l10n = AppLocalizations.of(context)!;
    final nowMinutes = DateTime.now().hour * 60 + DateTime.now().minute;
    // stats.nextTask (which feeds this card) is already scoped to today
    // and already excludes completed/skipped tasks, so a start time in
    // the past here can only mean one thing: the task's window opened
    // and nobody acted on it yet.
    final isOverdue = task.start < nowMinutes;
    return SoftCard(
      radius: 24,
      padding: const EdgeInsets.all(20),
      borderColor: isOverdue ? c.danger.withValues(alpha: 0.45) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(
                l10n.upNextLabel(
                    minutesToLabel(task.start, l10n, settings.timeFormat24),
                    minutesToLabel(task.start + task.duration, l10n,
                        settings.timeFormat24)),
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: c.textDim,
                    letterSpacing: 0.3)),
            if (isOverdue) ...[
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                    color: c.danger.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(5)),
                child: Text(l10n.overdueBadge,
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: c.dangerText)),
              ),
            ],
          ]),
          const SizedBox(height: 6),
          Text(task.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                  color: c.text)),
          const SizedBox(height: 18),
          Row(children: [
            if (task.link != null) ...[
              OutlinedButton(
                onPressed: () => openTaskLink(context, task.link!, l10n),
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.textDim,
                  side: BorderSide(color: c.softBorder),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: const Icon(Icons.open_in_new, size: 15),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () => onGoFocus(task.id),
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.primary,
                  foregroundColor: c.primaryInk,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                icon: Text(l10n.startFocusButton,
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w600)),
                label: const Icon(Icons.arrow_forward, size: 15),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

class _MiniTaskRow extends StatelessWidget {
  final Task task;
  final UserSettings settings;
  final VoidCallback onToggle;
  const _MiniTaskRow(
      {required this.task, required this.settings, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final l10n = AppLocalizations.of(context)!;
    final completed = task.status == TaskStatus.completed;
    final catColor = resolveCategoryInfo(
      task,
      customCategories: settings.customCategories,
    ).color;
    return SoftCard(
      radius: 16,
      shadow: false,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(children: [
        MrdCheckbox(checked: completed, onTap: onToggle),
        const SizedBox(width: 12),
        Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: catColor, shape: BoxShape.circle)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(task.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                decoration: completed ? TextDecoration.lineThrough : null,
                color: completed ? c.textFaint : c.text,
              )),
        ),
        const SizedBox(width: 10),
        // Was a monospace font, which fell back to an unrelated typeface
        // (and looked out of place next to Arabic and Cyrillic titles).
        Text(minutesToLabel(task.start, l10n, settings.timeFormat24),
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w500, color: c.textDim)),
      ]),
    );
  }
}

class _MiniHabitCard extends StatelessWidget {
  final HabitWithStats habit;
  final VoidCallback onTap;
  const _MiniHabitCard({required this.habit, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final l10n = AppLocalizations.of(context)!;
    final doneToday = habit.logs[dayKey(DateTime.now())] == true;
    return SoftCard(
      radius: 20,
      onTap: onTap,
      // Done today: a quiet green wash instead of the same card with a tiny
      // tick, so the list shows at a glance what is left.
      color: doneToday ? Color.alphaBlend(c.tint(c.success), c.surface) : null,
      borderColor: doneToday ? c.success.withValues(alpha: 0.35) : null,
      shadow: !doneToday,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(habit.emoji, style: const TextStyle(fontSize: 20)),
            if (doneToday)
              Container(
                width: 20,
                height: 20,
                decoration:
                    BoxDecoration(color: c.successText, shape: BoxShape.circle),
                child: Icon(Icons.check, size: 13, color: c.surface),
              ),
          ]),
          Text(habit.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 13.5, fontWeight: FontWeight.w600, color: c.text)),
          Row(children: [
            Icon(Icons.local_fire_department,
                size: 13, color: habit.streak > 0 ? c.warning : c.textFaint),
            const SizedBox(width: 4),
            Text(l10n.habitStreakDays(habit.streak),
                style: TextStyle(fontSize: 11.5, color: c.textDim)),
          ]),
        ],
      ),
    );
  }
}

class _MoreHabitsCard extends StatelessWidget {
  final int count;
  final VoidCallback onTap;
  const _MoreHabitsCard({required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final l10n = AppLocalizations.of(context)!;
    return SoftCard(
      radius: 20,
      shadow: false,
      onTap: onTap,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_circle_outline, size: 22, color: c.primaryText),
            const SizedBox(height: 6),
            Text(l10n.moreItemsLabel(count),
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c.primaryText)),
          ],
        ),
      ),
    );
  }
}

// Lightweight, one-field dialog behind the dismissible "add your name"
// banner — filling it in is the fastest path (no navigating away to
// Settings), and it's also reachable any time later from the Profile
// section in Settings if someone skips it here.
void _showQuickNameDialog(BuildContext context, MeridianStore store) {
  final l10n = AppLocalizations.of(context)!;
  final c = context.read<ThemeController>().colors;
  final ctrl = TextEditingController();
  showDialog(
    context: context,
    builder: (dialogCtx) {
      return AlertDialog(
        backgroundColor: c.bgElevated,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(l10n.whatShouldWeCallYouTitle,
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w600, color: c.text)),
        content: MrdBidiTextField(
          controller: ctrl,
          style: TextStyle(color: c.text, fontSize: 14),
          decoration: mrdInputDecoration(c, hint: l10n.yourNameHint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            style: TextButton.styleFrom(foregroundColor: c.textDim),
            child: Text(l10n.cancelLabel),
          ),
          ElevatedButton(
            onPressed: () {
              final name = ctrl.text.trim();
              if (name.isNotEmpty) {
                store.updateSettings((s) => s.copyWith(userName: name));
              }
              Navigator.of(dialogCtx).pop();
            },
            style: ElevatedButton.styleFrom(
                backgroundColor: c.primary, foregroundColor: c.primaryInk),
            child: Text(l10n.saveLabel),
          ),
        ],
      );
    },
  );
}

// Deliberately quiet: same border/surface language as every other card on
// this screen (no accent color, no icon-in-a-circle, no shadow) so it
// reads as a small, optional nudge rather than an interruption — and it
// only ever renders once (Dashboard already hides it once a name is set
// or the person taps "No thanks").
class _NameBanner extends StatelessWidget {
  final MeridianColors c;
  final VoidCallback onAdd;
  final VoidCallback onDismiss;

  const _NameBanner(
      {required this.c, required this.onAdd, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SoftCard(
      radius: 16,
      shadow: false,
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      child: Row(
        children: [
          Icon(Icons.waving_hand_outlined, size: 15, color: c.textFaint),
          const SizedBox(width: 8),
          Expanded(
            child: Text(l10n.addNameBannerText,
                style: TextStyle(fontSize: 12, color: c.textDim),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ),
          TextButton(
            onPressed: onAdd,
            style: TextButton.styleFrom(
              foregroundColor: c.primaryText,
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(l10n.addWord,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          ),
          IconButton(
            onPressed: onDismiss,
            tooltip: l10n.noThanksLabel,
            icon: Icon(Icons.close, size: 15, color: c.textFaint),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
          ),
        ],
      ),
    );
  }
}

// Same formula as _computeStats' productivityScore in meridian_store.dart,
// applied to a historical day so "vs yesterday" compares like with like.
// Kept in sync manually since HistoryDay doesn't store a precomputed
// score of its own.
int _historyDayScore(HistoryDay d) {
  final actionable = d.totalTasks - d.skipped;
  if (actionable <= 0) return 0;
  return clampInt(
    (((d.completed / actionable) * 70) +
            ((d.focusMinutes / 240).clamp(0, 1) * 30))
        .round(),
    0,
    100,
  );
}

String _signed(int n) => n >= 0 ? '+$n' : '$n';
