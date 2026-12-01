import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/models/domain.dart';
import 'package:meridian/store/meridian_store.dart';

void main() {
  group('Daily Stats & Productivity Score Calculation Tests', () {
    test('handles empty task list gracefully without division by zero', () {
      final stats = computeStatsForTesting([], 0);
      expect(stats.totalTasks, equals(0));
      expect(stats.completed, equals(0));
      expect(stats.pct, equals(0));
      expect(stats.focusMinutes, equals(0));
      expect(stats.nextTask, isNull);
      expect(stats.productivityScore, equals(0));
    });

    test('calculates perfect productivity score when all tasks and focus goal met', () {
      final tasks = [
        const Task(
          id: 't1',
          title: 'Deep Coding',
          category: TaskCategory.work,
          priority: TaskPriority.high,
          status: TaskStatus.completed,
          start: 540,
          duration: 120,
          notes: '',
          taskDate: '2026-09-29',
        ),
        const Task(
          id: 't2',
          title: 'Review PRs',
          category: TaskCategory.work,
          priority: TaskPriority.medium,
          status: TaskStatus.completed,
          start: 660,
          duration: 120,
          notes: '',
          taskDate: '2026-09-29',
        ),
      ];

      // Total focus = 120 + 120 = 240 mins (100% of 240 min goal), 100% task completion
      final stats = computeStatsForTesting(tasks, 0);
      expect(stats.totalTasks, equals(2));
      expect(stats.completed, equals(2));
      expect(stats.pct, equals(100));
      expect(stats.focusMinutes, equals(240));
      expect(stats.productivityScore, equals(100));
    });

    test('skipped tasks are excluded from actionable denominator', () {
      final tasks = [
        const Task(
          id: 't1',
          title: 'Finished Task',
          category: TaskCategory.personal,
          priority: TaskPriority.low,
          status: TaskStatus.completed,
          start: 540,
          duration: 60,
          notes: '',
          taskDate: '2026-09-29',
        ),
        const Task(
          id: 't2',
          title: 'Skipped Meeting',
          category: TaskCategory.work,
          priority: TaskPriority.low,
          status: TaskStatus.skipped,
          start: 600,
          duration: 30,
          notes: '',
          taskDate: '2026-09-29',
        ),
      ];

      final stats = computeStatsForTesting(tasks, 0);
      // Actionable is 2 - 1 = 1 task. 1 completed / 1 actionable = 100%
      expect(stats.pct, equals(100));
      expect(stats.skipped, equals(1));
    });

    test('nextTask picks earliest uncompleted non-skipped task', () {
      final tasks = [
        const Task(
          id: 't1',
          title: 'Later Task',
          category: TaskCategory.work,
          priority: TaskPriority.medium,
          status: TaskStatus.todo,
          start: 720, // 12:00
          duration: 60,
          notes: '',
          taskDate: '2026-09-29',
        ),
        const Task(
          id: 't2',
          title: 'Earliest Task',
          category: TaskCategory.work,
          priority: TaskPriority.high,
          status: TaskStatus.todo,
          start: 540, // 09:00
          duration: 60,
          notes: '',
          taskDate: '2026-09-29',
        ),
      ];

      final stats = computeStatsForTesting(tasks, 0);
      expect(stats.nextTask?.id, equals('t2'));
    });
  });
}
