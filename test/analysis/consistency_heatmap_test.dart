import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/analysis/consistency_heatmap_math.dart';
import 'package:meridian/models/domain.dart';
import 'package:meridian/utils/format_utils.dart';

void main() {
  group('Consistency Heatmap Math & Logic Tests', () {
    test('scoreToLevel maps values accurately', () {
      expect(scoreToLevel(0), equals(0));
      expect(scoreToLevel(15), equals(1));
      expect(scoreToLevel(25), equals(1));
      expect(scoreToLevel(26), equals(2));
      expect(scoreToLevel(60), equals(2));
      expect(scoreToLevel(75), equals(3));
      expect(scoreToLevel(100), equals(3));
      expect(scoreToLevel(101), equals(4));
      expect(scoreToLevel(250), equals(4));
    });

    test('computeActivityScore balances tasks, focus and habits', () {
      final scoreTasks = computeActivityScore(
        completedTasks: 2,
        focusMinutes: 0,
        habitsDone: 0,
      );
      expect(scoreTasks, equals(50));

      final scoreFocus = computeActivityScore(
        completedTasks: 0,
        focusMinutes: 60,
        habitsDone: 0,
      );
      expect(scoreFocus, equals(50));

      final scoreCombined = computeActivityScore(
        completedTasks: 2, // 50
        focusMinutes: 60, // 50
        habitsDone: 1, // 20
      );
      expect(scoreCombined, equals(120));
      expect(scoreToLevel(scoreCombined), equals(4));
    });

    test('dayRowIndex correctly supports Sunday and Monday week starts', () {
      // Monday = 1 in Dart
      final monday = DateTime(2026, 11, 16);
      expect(monday.weekday, equals(1));

      // Sunday = 7 in Dart
      final sunday = DateTime(2026, 11, 15);
      expect(sunday.weekday, equals(7));

      // weekStart = 1 (Monday): Monday is row 0, Sunday is row 6
      expect(dayRowIndex(monday, 1), equals(0));
      expect(dayRowIndex(sunday, 1), equals(6));

      // weekStart = 0 (Sunday): Sunday is row 0, Monday is row 1
      expect(dayRowIndex(sunday, 0), equals(0));
      expect(dayRowIndex(monday, 0), equals(1));
    });

    test('buildHeatmapMatrix calculates streaks accurately when today has activity', () {
      final now = DateTime(2026, 11, 16); // Monday
      final todayKey = dayKey(now);
      final yesterdayKey = dayKey(addDays(now, -1));
      final twoDaysAgoKey = dayKey(addDays(now, -2));

      final tasks = [
        Task(
          id: 't1',
          title: 'Task Today',
          category: TaskCategory.work,
          priority: TaskPriority.high,
          status: TaskStatus.completed,
          start: 540,
          duration: 60,
          notes: '',
          taskDate: todayKey,
        ),
        Task(
          id: 't2',
          title: 'Task Yesterday',
          category: TaskCategory.work,
          priority: TaskPriority.high,
          status: TaskStatus.completed,
          start: 540,
          duration: 60,
          notes: '',
          taskDate: yesterdayKey,
        ),
        Task(
          id: 't3',
          title: 'Task 2 Days Ago',
          category: TaskCategory.work,
          priority: TaskPriority.high,
          status: TaskStatus.completed,
          start: 540,
          duration: 60,
          notes: '',
          taskDate: twoDaysAgoKey,
        ),
      ];

      final matrix = buildHeatmapMatrix(
        tasks: tasks,
        focusLog: [],
        habits: [],
        now: now,
        weekStart: 1,
        weeksCount: 16,
      );

      expect(matrix.columns.length, equals(16));
      expect(matrix.stats.currentStreak, equals(3));
      expect(matrix.stats.longestStreak, equals(3));
      expect(matrix.stats.activeDays, equals(3));
    });

    test('buildHeatmapMatrix preserves active streak from yesterday when today has no activity yet', () {
      final now = DateTime(2026, 11, 16); // Monday morning, no tasks today yet
      final yesterdayKey = dayKey(addDays(now, -1));
      final twoDaysAgoKey = dayKey(addDays(now, -2));

      final tasks = [
        Task(
          id: 't2',
          title: 'Task Yesterday',
          category: TaskCategory.work,
          priority: TaskPriority.high,
          status: TaskStatus.completed,
          start: 540,
          duration: 60,
          notes: '',
          taskDate: yesterdayKey,
        ),
        Task(
          id: 't3',
          title: 'Task 2 Days Ago',
          category: TaskCategory.work,
          priority: TaskPriority.high,
          status: TaskStatus.completed,
          start: 540,
          duration: 60,
          notes: '',
          taskDate: twoDaysAgoKey,
        ),
      ];

      final matrix = buildHeatmapMatrix(
        tasks: tasks,
        focusLog: [],
        habits: [],
        now: now,
        weekStart: 1,
        weeksCount: 16,
      );

      // Streak stays alive from yesterday (2 days) until today ends
      expect(matrix.stats.currentStreak, equals(2));
      expect(matrix.stats.longestStreak, equals(2));
      expect(matrix.stats.activeDays, equals(2));
    });

    test('buildHeatmapMatrix drops streak to 0 if neither today nor yesterday has activity', () {
      final now = DateTime(2026, 11, 16);
      final fourDaysAgoKey = dayKey(addDays(now, -4));

      final tasks = [
        Task(
          id: 't_old',
          title: 'Task 4 Days Ago',
          category: TaskCategory.work,
          priority: TaskPriority.high,
          status: TaskStatus.completed,
          start: 540,
          duration: 60,
          notes: '',
          taskDate: fourDaysAgoKey,
        ),
      ];

      final matrix = buildHeatmapMatrix(
        tasks: tasks,
        focusLog: [],
        habits: [],
        now: now,
        weekStart: 1,
        weeksCount: 16,
      );

      expect(matrix.stats.currentStreak, equals(0));
      expect(matrix.stats.longestStreak, equals(1));
      expect(matrix.stats.activeDays, equals(1));
    });
  });
}
