import '../store/active_streak.dart';
import '../utils/format_utils.dart';
import 'domain.dart';

/// What the "victory card" brags about: the numbers of one day.
class VictoryStats {
  const VictoryStats({
    required this.date,
    required this.focusMinutes,
    required this.tasksDone,
    required this.streakDays,
    required this.habitsDone,
  });

  final DateTime date;
  final int focusMinutes;
  final int tasksDone;

  /// Days in a row with something done (see [activeStreakDays]).
  final int streakDays;
  final int habitsDone;

  /// Whether there is anything worth showing off yet.
  bool get hasAnything => focusMinutes > 0 || tasksDone > 0;

  factory VictoryStats.fromData({
    required DayStats stats,
    required Iterable<HabitWithStats> habits,
    required Iterable<Task> tasks,
    required Iterable<FocusLogEntry> focusLog,
    required DateTime now,
  }) {
    final todayKey = dayKey(now);
    return VictoryStats(
      date: now,
      focusMinutes: stats.focusMinutes,
      tasksDone: stats.completed,
      streakDays: activeStreakDays(tasks: tasks, focusLog: focusLog, today: now),
      habitsDone: habits.where((h) => h.logs[todayKey] == true).length,
    );
  }
}
