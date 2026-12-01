import 'dart:math' as math;
import '../models/domain.dart';
import '../utils/format_utils.dart';

/// A single day cell within the consistency heatmap.
class HeatmapDay {
  final String dateKey; // YYYY-MM-DD
  final DateTime date;
  final int completedTasks;
  final int totalTasks;
  final int focusMinutes;
  final int habitsDone;
  final int totalHabits;
  final int score;
  final int level; // 0 (inactive), 1 (light), 2 (moderate), 3 (strong), 4 (apex)
  final bool isToday;
  final bool isFuture;

  const HeatmapDay({
    required this.dateKey,
    required this.date,
    required this.completedTasks,
    required this.totalTasks,
    required this.focusMinutes,
    required this.habitsDone,
    required this.totalHabits,
    required this.score,
    required this.level,
    required this.isToday,
    required this.isFuture,
  });

  bool get hasActivity =>
      completedTasks > 0 || focusMinutes > 0 || habitsDone > 0;
}

class HeatmapMonthLabel {
  final String label;
  final int columnIndex;

  const HeatmapMonthLabel({required this.label, required this.columnIndex});
}

class HeatmapStats {
  final int currentStreak;
  final int longestStreak;
  final int activeDays;
  final int totalDays;
  final int consistencyPct;

  const HeatmapStats({
    required this.currentStreak,
    required this.longestStreak,
    required this.activeDays,
    required this.totalDays,
    required this.consistencyPct,
  });
}

class HeatmapMatrix {
  final List<List<HeatmapDay>> columns; // Each column is a week of 7 days
  final List<HeatmapMonthLabel> monthLabels;
  final HeatmapStats stats;
  final List<HeatmapDay> pastAndTodayDays;

  const HeatmapMatrix({
    required this.columns,
    required this.monthLabels,
    required this.stats,
    required this.pastAndTodayDays,
  });
}

/// Computes a weighted activity score from the three core dimensions:
///  - 25 pts per completed task
///  - ~25 pts per 30 minutes of focus (~0.83 pts per min)
///  - 20 pts per completed habit
int computeActivityScore({
  required int completedTasks,
  required int focusMinutes,
  required int habitsDone,
}) {
  final taskPts = completedTasks * 25;
  final focusPts = (focusMinutes * (25.0 / 30.0)).round();
  final habitPts = habitsDone * 20;
  return taskPts + focusPts + habitPts;
}

/// Maps a raw activity score to an intensity level from 0 to 4.
int scoreToLevel(int score) {
  if (score <= 0) return 0;
  if (score <= 25) return 1;
  if (score <= 60) return 2;
  if (score <= 100) return 3;
  return 4;
}

/// Returns the row index (0..6) for [d] given [weekStart] (0 = Sunday, 1 = Monday).
int dayRowIndex(DateTime d, int weekStart) {
  if (weekStart == 1) {
    return d.weekday - 1; // Mon=1 -> 0 ... Sun=7 -> 6
  } else {
    return d.weekday % 7; // Sun=7 -> 0, Mon=1 -> 1 ... Sat=6 -> 6
  }
}

/// Builds the complete HeatmapMatrix over [weeksCount] weeks up to [now].
HeatmapMatrix buildHeatmapMatrix({
  required List<Task> tasks,
  required List<FocusLogEntry> focusLog,
  required List<HabitWithStats> habits,
  required DateTime now,
  int weekStart = 1, // 0 = Sunday, 1 = Monday
  int weeksCount = 26, // default 26 weeks (~6 months)
}) {
  final today = DateTime(now.year, now.month, now.day);
  final todayKey = dayKey(today);

  // Group tasks by date
  final tasksByDate = <String, List<Task>>{};
  for (final t in tasks) {
    tasksByDate.putIfAbsent(t.taskDate, () => []).add(t);
  }

  // Group focus minutes by date
  final focusByDate = <String, int>{};
  for (final f in focusLog) {
    final k = dayKey(DateTime.fromMillisecondsSinceEpoch(f.at));
    focusByDate[k] = (focusByDate[k] ?? 0) + f.minutes;
  }

  // Pre-calculate habits count
  final totalHabitsCount = habits.length;

  // Determine end of the current week column
  final todayRow = dayRowIndex(today, weekStart);
  final daysToEndOfWeek = 6 - todayRow;
  final currentWeekEnd = addDays(today, daysToEndOfWeek);

  // Grid start
  final totalGridDays = weeksCount * 7;
  final gridStart = addDays(currentWeekEnd, -(totalGridDays - 1));

  final columns = <List<HeatmapDay>>[];
  final allPastAndToday = <HeatmapDay>[];
  final monthLabels = <HeatmapMonthLabel>[];
  int? lastMonthRecorded;

  for (var col = 0; col < weeksCount; col++) {
    final weekDays = <HeatmapDay>[];

    for (var row = 0; row < 7; row++) {
      final dayDate = addDays(gridStart, col * 7 + row);
      final key = dayKey(dayDate);
      final isFuture = dayDate.isAfter(today);
      final isToday = key == todayKey;

      int completedTasks = 0;
      int totalTasks = 0;
      int focusMins = 0;
      int habitsDone = 0;

      if (!isFuture) {
        final dayTasks = tasksByDate[key] ?? const [];
        totalTasks = dayTasks.length;
        completedTasks =
            dayTasks.where((t) => t.status == TaskStatus.completed).length;
        focusMins = focusByDate[key] ?? 0;

        for (final h in habits) {
          if (h.logs[key] == true) {
            habitsDone++;
          }
        }
      }

      final score = isFuture
          ? 0
          : computeActivityScore(
              completedTasks: completedTasks,
              focusMinutes: focusMins,
              habitsDone: habitsDone,
            );
      final level = isFuture ? 0 : scoreToLevel(score);

      final heatmapDay = HeatmapDay(
        dateKey: key,
        date: dayDate,
        completedTasks: completedTasks,
        totalTasks: totalTasks,
        focusMinutes: focusMins,
        habitsDone: habitsDone,
        totalHabits: totalHabitsCount,
        score: score,
        level: level,
        isToday: isToday,
        isFuture: isFuture,
      );

      weekDays.add(heatmapDay);

      if (!isFuture) {
        allPastAndToday.add(heatmapDay);
      }
    }

    columns.add(weekDays);

    // Track month label on middle day of week (row 3)
    final midDay = weekDays[3].date;
    if (midDay.month != lastMonthRecorded) {
      lastMonthRecorded = midDay.month;
      monthLabels.add(HeatmapMonthLabel(
        label: _monthAbbr(midDay.month),
        columnIndex: col,
      ));
    }
  }

  // Compute Streaks & Statistics
  // Build a fast lookup of activity by dayKey for past days
  final dayByDateKey = <String, HeatmapDay>{
    for (final d in allPastAndToday) d.dateKey: d,
  };

  // 1. Current Streak:
  int currentStreak = 0;
  final todayDayObj = dayByDateKey[todayKey];
  DateTime checkDate;

  if (todayDayObj != null && todayDayObj.hasActivity) {
    currentStreak = 1;
    checkDate = addDays(today, -1);
  } else {
    // If today has no activity yet, check yesterday so the active streak doesn't prematurely drop to 0
    final yesterdayDate = addDays(today, -1);
    final yesterdayObj = dayByDateKey[dayKey(yesterdayDate)];
    if (yesterdayObj != null && yesterdayObj.hasActivity) {
      currentStreak = 1;
      checkDate = addDays(yesterdayDate, -1);
    } else {
      currentStreak = 0;
      checkDate = addDays(today, -1); // will break loop immediately
    }
  }

  if (currentStreak > 0) {
    while (true) {
      final k = dayKey(checkDate);
      final obj = dayByDateKey[k];
      if (obj != null && obj.hasActivity) {
        currentStreak++;
        checkDate = addDays(checkDate, -1);
      } else {
        break;
      }
    }
  }

  // 2. Longest Streak across all observed days:
  int longestStreak = 0;
  int runningStreak = 0;

  // Walk chronologically
  final sortedPastDays = List<HeatmapDay>.from(allPastAndToday)
    ..sort((a, b) => a.date.compareTo(b.date));

  for (final d in sortedPastDays) {
    if (d.hasActivity) {
      runningStreak++;
      if (runningStreak > longestStreak) {
        longestStreak = runningStreak;
      }
    } else {
      runningStreak = 0;
    }
  }

  longestStreak = math.max(longestStreak, currentStreak);

  final activeDays = allPastAndToday.where((d) => d.hasActivity).length;
  final totalDays = allPastAndToday.length;
  final consistencyPct =
      totalDays > 0 ? ((activeDays / totalDays) * 100).round() : 0;

  final stats = HeatmapStats(
    currentStreak: currentStreak,
    longestStreak: longestStreak,
    activeDays: activeDays,
    totalDays: totalDays,
    consistencyPct: consistencyPct,
  );

  return HeatmapMatrix(
    columns: columns,
    monthLabels: monthLabels,
    stats: stats,
    pastAndTodayDays: allPastAndToday,
  );
}

String _monthAbbr(int month) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return (month >= 1 && month <= 12) ? months[month - 1] : '';
}
