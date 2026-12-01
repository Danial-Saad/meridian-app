import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/models/domain.dart';
import 'package:meridian/utils/format_utils.dart';

void main() {
  group('Delay & Overdue Analysis Logic Tests', () {
    final now = DateTime.now();
    final today = dayKey(now);
    final yesterday = dayKey(now.subtract(const Duration(days: 1)));
    final threeDaysAgo = dayKey(now.subtract(const Duration(days: 3)));

    test('correctly identifies overdue tasks while excluding skipped/completed tasks', () {
      final tasks = [
        Task(
          id: 't1',
          title: 'Unfinished past task',
          category: TaskCategory.work,
          priority: TaskPriority.high,
          status: TaskStatus.todo,
          start: 540,
          duration: 60,
          notes: '',
          taskDate: yesterday,
        ),
        Task(
          id: 't2',
          title: 'Skipped past task',
          category: TaskCategory.personal,
          priority: TaskPriority.low,
          status: TaskStatus.skipped,
          start: 600,
          duration: 30,
          notes: '',
          taskDate: yesterday,
        ),
        Task(
          id: 't3',
          title: 'Completed past task',
          category: TaskCategory.study,
          priority: TaskPriority.medium,
          status: TaskStatus.completed,
          start: 660,
          duration: 45,
          notes: '',
          taskDate: threeDaysAgo,
        ),
        Task(
          id: 't4',
          title: 'Active today task',
          category: TaskCategory.health,
          priority: TaskPriority.medium,
          status: TaskStatus.inProgress,
          start: 720,
          duration: 60,
          notes: '',
          taskDate: today,
        ),
      ];

      final overdueTasks = tasks.where((t) =>
          (t.status == TaskStatus.todo || t.status == TaskStatus.inProgress) &&
          t.taskDate.compareTo(today) < 0).toList();

      expect(overdueTasks.length, equals(1));
      expect(overdueTasks.first.id, equals('t1'));
    });

    test('calculates cumulative delay amount between originalDate and current taskDate', () {
      final delayedTask = Task(
        id: 't1',
        title: 'Rescheduled task',
        category: TaskCategory.work,
        priority: TaskPriority.urgent,
        status: TaskStatus.todo,
        start: 540,
        duration: 60,
        notes: '',
        taskDate: today,
        postponedCount: 2,
        originalDate: threeDaysAgo,
      );

      final delayDays = parseDayKey(delayedTask.taskDate)
          .difference(parseDayKey(delayedTask.originalDate!))
          .inDays;

      expect(delayDays, equals(3));
      expect(delayedTask.postponedCount, equals(2));
    });
  });
}
