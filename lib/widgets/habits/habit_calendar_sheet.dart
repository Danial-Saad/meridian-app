import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../models/domain.dart';
import '../../store/habit_math.dart';
import '../../store/meridian_store.dart';
import '../../theme/app_theme.dart';
import '../../utils/format_utils.dart';

/// Opens the monthly calendar for one habit: every day of a month in its real
/// state (done / missed / still open / before the habit existed), with a tap
/// flipping a day between done and not done — the way to fix a day that was
/// forgotten, or ticked by mistake.
///
/// Takes the habit's id, not the habit: the sheet reads it from the store on
/// every rebuild, so the streak / month numbers above the grid and the squares
/// themselves update the instant a day is flipped.
Future<void> showHabitCalendar(BuildContext context,
    {required String habitId}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => HabitCalendarSheet(habitId: habitId),
  );
}

class HabitCalendarSheet extends StatefulWidget {
  final String habitId;
  const HabitCalendarSheet({super.key, required this.habitId});

  @override
  State<HabitCalendarSheet> createState() => _HabitCalendarSheetState();
}

class _HabitCalendarSheetState extends State<HabitCalendarSheet> {
  // First day of the month on display.
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
  }

  void _shiftMonth(int delta) {
    setState(() => _month = DateTime(_month.year, _month.month + delta));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final l10n = AppLocalizations.of(context)!;
    final store = context.watch<MeridianStore>();
    final matches = store.habits.where((x) => x.id == widget.habitId);
    if (matches.isEmpty) return const SizedBox.shrink();
    final h = matches.first;
    final createdDate = h.habit.createdDate;
    final color = hexToColor(h.color);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final startDay = habitStartDay(createdDate, today);
    final firstMonth = DateTime(startDay.year, startDay.month);
    final thisMonth = DateTime(today.year, today.month);
    // No browsing before the month the habit was created in, or past the
    // current month: there is nothing to see or fix outside that range.
    final canGoBack = _month.isAfter(firstMonth);
    final canGoForward = _month.isBefore(thisMonth);

    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final monthRate = habitRateForRange(
        logs: h.logs,
        createdDate: createdDate,
        today: today,
        from: _month,
        to: DateTime(_month.year, _month.month, daysInMonth));

    final material = MaterialLocalizations.of(context);
    final weekStart = store.settings.weekStart; // 0 = Sunday, 1 = Monday
    // narrowWeekdays is Sunday-first; rotate it to the person's week start.
    final weekdayHeaders = [
      for (var i = 0; i < 7; i++) material.narrowWeekdays[(weekStart + i) % 7],
    ];
    // Blank cells before the 1st: DateTime.weekday is Mon=1..Sun=7, so
    // `% 7` gives a Sunday-first index (Sun=0), shifted by the week start.
    final leadingBlanks = ((_month.weekday % 7) - weekStart + 7) % 7;

    final cells = <Widget>[
      for (var i = 0; i < leadingBlanks; i++) const SizedBox.shrink(),
      for (var dayNumber = 1; dayNumber <= daysInMonth; dayNumber++)
        _buildDayCell(
          context,
          c: c,
          l10n: l10n,
          color: color,
          habit: h,
          today: today,
          day: DateTime(_month.year, _month.month, dayNumber),
        ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: c.bgElevated,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border.all(color: c.border),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                      color: c.border, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10)),
                    child: Text(h.emoji, style: const TextStyle(fontSize: 18)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(h.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: c.text)),
                  ),
                  IconButton(
                      tooltip: l10n.closeTooltip,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.close, color: c.textDim)),
                ],
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                    child: _SheetStat(
                        icon: Icons.local_fire_department,
                        value: '${h.streak}',
                        label: l10n.streakLabel,
                        color: h.streak > 0 ? c.warning : null)),
                const SizedBox(width: 8),
                Expanded(
                    child: _SheetStat(
                        icon: Icons.emoji_events_outlined,
                        value: '${h.best}',
                        label: l10n.bestLabel)),
                const SizedBox(width: 8),
                Expanded(
                    child: _SheetStat(
                        icon: Icons.percent,
                        // "—" when nothing counts yet (e.g. a habit created
                        // today and not done yet) instead of a misleading 0%.
                        value: monthRate.isEmpty
                            ? '—'
                            : '${monthRate.percent}%',
                        label: l10n.habitCalendarMonthLabel)),
              ]),
              const SizedBox(height: 14),
              Row(
                children: [
                  IconButton(
                      tooltip: l10n.habitCalendarPrevMonth,
                      color: c.textDim,
                      disabledColor: c.textFaint.withValues(alpha: 0.35),
                      onPressed: canGoBack ? () => _shiftMonth(-1) : null,
                      icon: const Icon(Icons.chevron_left)),
                  Expanded(
                    child: Text(material.formatMonthYear(_month),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: c.text)),
                  ),
                  IconButton(
                      tooltip: l10n.habitCalendarNextMonth,
                      color: c.textDim,
                      disabledColor: c.textFaint.withValues(alpha: 0.35),
                      onPressed: canGoForward ? () => _shiftMonth(1) : null,
                      icon: const Icon(Icons.chevron_right)),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  for (final label in weekdayHeaders)
                    Expanded(
                      child: Center(
                        child: Text(label,
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: c.textFaint)),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              // Zero spacing between cells (each cell pads itself) so the
              // seven columns line up exactly with the weekday header above.
              GridView.count(
                crossAxisCount: 7,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: cells,
              ),
              const SizedBox(height: 8),
              Text(l10n.habitCalendarHint,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: c.textFaint)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDayCell(
    BuildContext context, {
    required MeridianColors c,
    required AppLocalizations l10n,
    required Color color,
    required HabitWithStats habit,
    required DateTime today,
    required DateTime day,
  }) {
    final state = habitDayState(
        logs: habit.logs,
        createdDate: habit.habit.createdDate,
        day: day,
        today: today);

    String? stateText;
    if (state == HabitDayState.done) {
      stateText = l10n.habitDayDoneLabel;
    } else if (state == HabitDayState.missed) {
      stateText = l10n.habitDayMissedLabel;
    } else if (state == HabitDayState.open) {
      stateText = l10n.habitDayOpenLabel;
    }
    final dateText = fmtDateShort(day, l10n);

    return _CalendarDayCell(
      day: day,
      state: state,
      color: color,
      c: c,
      semanticsLabel: stateText == null ? dateText : '$dateText, $stateText',
      onTap: habitDayIsEditable(state)
          ? () => context.read<MeridianStore>().toggleHabitDay(habit.id, day)
          : null,
    );
  }
}

/// One day of the calendar. The state is told apart by shape as well as
/// colour (a ✓ on done days, a ✕ on missed ones, an empty outline for a day
/// that is still open), so it never relies on colour alone.
class _CalendarDayCell extends StatelessWidget {
  final DateTime day;
  final HabitDayState state;
  final Color color;
  final MeridianColors c;
  final String semanticsLabel;
  final VoidCallback? onTap;

  const _CalendarDayCell({
    required this.day,
    required this.state,
    required this.color,
    required this.c,
    required this.semanticsLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final Color textColor;
    Color? fill;
    Color? borderColor;
    IconData? markIcon;
    if (state == HabitDayState.done) {
      fill = color.withValues(alpha: 0.9);
      textColor = ThemeData.estimateBrightnessForColor(color) == Brightness.dark
          ? Colors.white
          : Colors.black87;
      markIcon = Icons.check;
    } else if (state == HabitDayState.missed) {
      fill = c.danger.withValues(alpha: 0.9);
      textColor = Colors.white;
      markIcon = Icons.close;
    } else if (state == HabitDayState.open) {
      borderColor = color;
      textColor = c.text;
    } else {
      // Before the habit existed, or in the future: there is nothing to show
      // and nothing to change.
      textColor = c.textFaint.withValues(alpha: 0.45);
    }

    return Padding(
      padding: const EdgeInsets.all(3),
      child: Semantics(
        button: onTap != null,
        label: semanticsLabel,
        // excludeSemantics drops the InkWell's own tap action, so it is
        // re-declared here for screen readers.
        onTap: onTap,
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(10),
              border: borderColor == null
                  ? null
                  : Border.all(color: borderColor, width: 1.5),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${day.day}',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: textColor)),
                  if (markIcon != null)
                    Icon(markIcon, size: 12, color: textColor),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Same look as the stat tiles on the habit card (kept separate because that
/// one is private to habits_screen.dart).
class _SheetStat extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color? color;
  const _SheetStat(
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
          color: c.surface, borderRadius: BorderRadius.circular(10)),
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
