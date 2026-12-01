import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/models/domain.dart';
import 'package:meridian/store/history.dart';

void main() {
  group('Analytics Range & Rolling Week Tests', () {
    test('rolling 7-day week preserves tasks completed on previous day regardless of weekday', () {
      final now = DateTime.now();
      final yesterday = now.subtract(const Duration(days: 1));
      final yesterdayKey = '${yesterday.year}-${yesterday.month.toString().padLeft(2, '0')}-${yesterday.day.toString().padLeft(2, '0')}';

      final tasks = [
        Task(
          id: 't-yesterday',
          title: 'Yesterday Completed Task',
          category: TaskCategory.work,
          priority: TaskPriority.high,
          status: TaskStatus.completed,
          start: 540,
          duration: 60,
          notes: '',
          taskDate: yesterdayKey,
        ),
      ];

      final history = buildHistory(tasks, []);
      expect(history.length, equals(28));

      // With rolling 7 days:
      const weekWindowLength = 7;
      final weekSlice = history.sublist(math.max(0, history.length - weekWindowLength));

      expect(weekSlice.length, equals(7));
      final totalCompletedInWeek = weekSlice.fold<int>(0, (s, d) => s + d.completed);
      final totalTasksInWeek = weekSlice.fold<int>(0, (s, d) => s + d.totalTasks);

      // Yesterday's task MUST be counted in the week view
      expect(totalTasksInWeek, equals(1));
      expect(totalCompletedInWeek, equals(1));
    });

    test('sublist bounds check never crashes if history is shorter than expected', () {
      final shortHistory = <HistoryDay>[
        const HistoryDay(
          date: '2026-11-16',
          totalTasks: 2,
          completed: 2,
          skipped: 0,
          focusMinutes: 60,
        ),
      ];

      const weekWindowLength = 7;
      final weekSlice = shortHistory.sublist(math.max(0, shortHistory.length - weekWindowLength));
      expect(weekSlice.length, equals(1));
      expect(weekSlice.first.completed, equals(2));

      final monthSlice = shortHistory.sublist(math.max(0, shortHistory.length - 28));
      expect(monthSlice.length, equals(1));
      expect(monthSlice.first.completed, equals(2));
    });
  });
}
