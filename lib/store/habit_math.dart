import '../models/domain.dart';
import '../utils/format_utils.dart';

// Shared rules for how a habit's days are classified and how its completion
// percentage is computed. Everything here is a pure function of the habit's
// `logs` + `createdDate` + "today", so the Habits card, the monthly calendar,
// Analytics and the tests all agree — they used to each re-derive these rules
// (and disagree about whether today counts as a miss).
//
// A "day" is a LOCAL calendar day, handled as a midnight DateTime and keyed as
// "YYYY-MM-DD" (see dayKey / parseDayKey in format_utils.dart).

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// How one calendar day of one habit is shown and counted.
enum HabitDayState {
  /// The day has a log.
  done,

  /// A closed day (from the day the habit was created up to yesterday) with no
  /// log. This is the red ✕.
  missed,

  /// Today, not logged yet. There is still time, so it is neither done nor
  /// missed: it is shown as an empty outlined square and is left out of the
  /// percentage until it is done (or until midnight turns it into [missed]).
  open,

  /// A day before the habit was created (and without a log): the habit did not
  /// exist yet, so there is nothing to miss.
  beforeStart,

  /// A day after today.
  future,
}

/// The first day a habit counts: its creation day, but never later than
/// [today] (a creation date in the future — the phone clock was moved back, or
/// bad data — is treated as today so the habit still shows up).
DateTime habitStartDay(String createdDate, DateTime today) {
  final created = _dateOnly(parseDayKey(createdDate));
  final t = _dateOnly(today);
  return created.isAfter(t) ? t : created;
}

/// Classifies [day] for a habit with the given [logs] / [createdDate].
HabitDayState habitDayState({
  required Map<String, bool> logs,
  required String createdDate,
  required DateTime day,
  required DateTime today,
}) {
  final d = _dateOnly(day);
  final t = _dateOnly(today);
  if (d.isAfter(t)) return HabitDayState.future;
  if (logs[dayKey(d)] == true) return HabitDayState.done;
  if (d.isBefore(habitStartDay(createdDate, t))) {
    return HabitDayState.beforeStart;
  }
  return d == t ? HabitDayState.open : HabitDayState.missed;
}

/// Whether tapping this day in the calendar may flip it. Days before the
/// habit existed and days in the future are locked.
bool habitDayIsEditable(HabitDayState state) =>
    state == HabitDayState.done ||
    state == HabitDayState.missed ||
    state == HabitDayState.open;

/// "[done] of [window] days" and the percentage derived from it.
class HabitRate {
  /// Days with a log inside the window.
  final int done;

  /// Days that count: from the first eligible day to the last closed day (or
  /// to today, once today is done).
  final int window;

  const HabitRate({required this.done, required this.window});

  /// 0 when nothing counts yet (a habit created today and not done yet).
  /// Rounded half away from zero, like `num.round()` everywhere else.
  int get percent => window <= 0 ? 0 : ((done / window) * 100).round();

  /// Closed days inside the window without a log.
  int get missed => window - done;

  /// True when no day counts yet, so a percentage would be meaningless.
  bool get isEmpty => window <= 0;
}

/// Completion rate over the inclusive range [from]..[to], using the rules the
/// whole Habits section shares:
///
///  * Days before the habit was created don't count (no penalty for the time
///    before it existed).
///  * Days after today don't count.
///  * Today counts only once it is done. While it is still open it is neither
///    a hit nor a miss, so a perfect streak reads 100% all day instead of
///    dipping at midnight and recovering when the button is pressed. After
///    midnight an unlogged day is a plain miss.
///
/// [today] must be the current local day.
HabitRate habitRateForRange({
  required Map<String, bool> logs,
  required String createdDate,
  required DateTime today,
  required DateTime from,
  required DateTime to,
}) {
  final t = _dateOnly(today);
  var start = _dateOnly(from);
  final birth = habitStartDay(createdDate, t);
  if (start.isBefore(birth)) start = birth;
  var end = _dateOnly(to);
  if (end.isAfter(t)) end = t;
  if (end == t && logs[dayKey(t)] != true) end = addDays(t, -1);
  if (end.isBefore(start)) return const HabitRate(done: 0, window: 0);

  final window = daysBetween(start, end) + 1;
  var done = 0;
  var d = start;
  for (var i = 0; i < window; i++) {
    if (logs[dayKey(d)] == true) done++;
    d = addDays(d, 1);
  }
  return HabitRate(done: done, window: window);
}

/// Completion rate pooled over every habit in [habits] for the inclusive range
/// [from]..[to]: all hits divided by all counted days, each habit judged by
/// [habitRateForRange] (so a habit never pays for days before it existed, and
/// an open today is neither a hit nor a miss).
///
/// This is the one number the Analytics screen shows as "Average Habit
/// Consistency"; going through the same per-habit rule is what keeps it in
/// agreement with the percentages on the Habits screen.
HabitRate pooledHabitRate({
  required Iterable<Habit> habits,
  required DateTime today,
  required DateTime from,
  required DateTime to,
}) {
  var done = 0;
  var window = 0;
  for (final h in habits) {
    final r = habitRateForRange(
      logs: h.logs,
      createdDate: h.createdDate,
      today: today,
      from: from,
      to: to,
    );
    done += r.done;
    window += r.window;
  }
  return HabitRate(done: done, window: window);
}

/// Where a habit stands against its optional duration goal.
enum HabitGoalPhase {
  /// The goal's start date is still in the future.
  notStarted,

  /// Today is inside the goal period.
  running,

  /// The goal period is over.
  reached,
}

class HabitGoalProgress {
  final HabitGoalPhase phase;

  /// First day of the goal period.
  final DateTime start;

  /// Last day of the goal period (inclusive).
  final DateTime end;

  /// Length of the goal in days.
  final int totalDays;

  /// 1-based day of the goal that today is: 0 before the start, [totalDays]
  /// once it is over.
  final int dayNumber;

  const HabitGoalProgress({
    required this.phase,
    required this.start,
    required this.end,
    required this.totalDays,
    required this.dayNumber,
  });

  /// 0..1 for the progress bar.
  double get fraction =>
      totalDays <= 0 ? 0.0 : (dayNumber / totalDays).clamp(0.0, 1.0).toDouble();
}

/// Progress of [habit] against its goal as of [today], or null when the habit
/// has no (valid) goal. The goal is calendar-based: "day 34 of 90" counts
/// elapsed days from the chosen start date, whether or not each day was done —
/// the percentage and the calendar already say how well it went.
HabitGoalProgress? habitGoalProgress(Habit habit, DateTime today) {
  final startKey = habit.goalStart;
  final days = habit.goalDays;
  if (startKey == null || days == null || days < 1) return null;
  final start = _dateOnly(parseDayKey(startKey));
  final end = addDays(start, days - 1);
  final t = _dateOnly(today);
  if (t.isBefore(start)) {
    return HabitGoalProgress(
      phase: HabitGoalPhase.notStarted,
      start: start,
      end: end,
      totalDays: days,
      dayNumber: 0,
    );
  }
  if (t.isAfter(end)) {
    return HabitGoalProgress(
      phase: HabitGoalPhase.reached,
      start: start,
      end: end,
      totalDays: days,
      dayNumber: days,
    );
  }
  return HabitGoalProgress(
    phase: HabitGoalPhase.running,
    start: start,
    end: end,
    totalDays: days,
    dayNumber: daysBetween(start, t) + 1,
  );
}
