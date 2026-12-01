import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/models/domain.dart';

void main() {
  group('Domain Models Tests', () {
    test('TaskStatus wire mapping converts accurately', () {
      expect(taskStatusToWire(TaskStatus.todo), equals('todo'));
      expect(taskStatusToWire(TaskStatus.inProgress), equals('in_progress'));
      expect(taskStatusToWire(TaskStatus.completed), equals('completed'));
      expect(taskStatusToWire(TaskStatus.skipped), equals('skipped'));

      expect(taskStatusFromWire('todo'), equals(TaskStatus.todo));
      expect(taskStatusFromWire('in_progress'), equals(TaskStatus.inProgress));
      expect(taskStatusFromWire('completed'), equals(TaskStatus.completed));
      expect(taskStatusFromWire('skipped'), equals(TaskStatus.skipped));
      expect(taskStatusFromWire('unknown_value'), equals(TaskStatus.todo));
    });

    test('Task serialization and copyWith works properly', () {
      const task = Task(
        id: 'task-101',
        title: 'Complete UI Test',
        category: TaskCategory.work,
        priority: TaskPriority.high,
        status: TaskStatus.todo,
        start: 540,
        duration: 60,
        notes: 'Important task',
        taskDate: '2026-09-29',
        postponedCount: 1,
        originalDate: '2026-09-28',
      );

      final json = task.toJson();
      expect(json['id'], equals('task-101'));
      expect(json['title'], equals('Complete UI Test'));
      expect(json['category'], equals('work'));
      expect(json['priority'], equals('high'));
      expect(json['status'], equals('todo'));
      expect(json['postponedCount'], equals(1));
      expect(json['originalDate'], equals('2026-09-28'));

      final fromJson = Task.fromJson(json);
      expect(fromJson.id, equals(task.id));
      expect(fromJson.title, equals(task.title));
      expect(fromJson.postponedCount, equals(1));
      expect(fromJson.originalDate, equals('2026-09-28'));

      final modified = task.copyWith(
        title: 'Updated Title',
        status: TaskStatus.completed,
      );
      expect(modified.title, equals('Updated Title'));
      expect(modified.status, equals(TaskStatus.completed));
      expect(modified.id, equals(task.id));
    });

    test('Habit serialization and copyWith works properly', () {
      const habit = Habit(
        id: 'habit-101',
        name: 'Morning Meditation',
        emoji: '🧘',
        color: '#34D399',
        logs: {
          '2026-09-27': true,
          '2026-09-28': true,
          '2026-09-29': true,
        },
        createdDate: '2026-09-01',
      );

      final json = habit.toJson();
      expect(json['id'], equals('habit-101'));
      expect(json['name'], equals('Morning Meditation'));
      expect(json['emoji'], equals('🧘'));

      final restored = Habit.fromJson(json);
      expect(restored.id, equals(habit.id));
      expect(restored.logs['2026-09-28'], isTrue);
    });

    test('UserSettings defaults provide safe starting values', () {
      final settings = UserSettings.defaults();
      expect(settings.pomodoroFocus, equals(25));
      expect(settings.pomodoroBreak, equals(5));
      expect(settings.weekStart, isIn([0, 1]));
      expect(settings.notificationsEnabled, isTrue);
    });
  });
}
