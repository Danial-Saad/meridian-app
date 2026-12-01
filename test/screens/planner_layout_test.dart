import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/models/domain.dart';
import 'package:meridian/screens/planner_screen.dart';

void main() {
  group('Planner Column Layout Algorithm Tests', () {
    Task createTask(String id, int startMins, int durationMins) {
      return Task(
        id: id,
        title: 'Task $id',
        category: TaskCategory.work,
        priority: TaskPriority.medium,
        status: TaskStatus.todo,
        start: startMins,
        duration: durationMins,
        notes: '',
        taskDate: '2026-09-29',
      );
    }

    test('empty task list returns empty positioned list', () {
      final positioned = layoutColumns([]);
      expect(positioned, isEmpty);
    });

    test('single task occupies single full-width column', () {
      final task = createTask('t1', 540, 60); // 09:00 - 10:00
      final positioned = layoutColumns([task]);

      expect(positioned.length, equals(1));
      expect(positioned.first.col, equals(0));
      expect(positioned.first.colCount, equals(1));
    });

    test('consecutive non-overlapping tasks do not conflict', () {
      final t1 = createTask('t1', 540, 60); // 09:00 - 10:00
      final t2 = createTask('t2', 600, 60); // 10:00 - 11:00
      final positioned = layoutColumns([t1, t2]);

      expect(positioned.length, equals(2));
      for (final p in positioned) {
        expect(p.col, equals(0));
        expect(p.colCount, equals(1));
      }
    });

    test('two overlapping tasks are split into two parallel columns', () {
      final t1 = createTask('t1', 540, 60); // 09:00 - 10:00
      final t2 = createTask('t2', 570, 60); // 09:30 - 10:30
      final positioned = layoutColumns([t1, t2]);

      expect(positioned.length, equals(2));
      final p1 = positioned.firstWhere((p) => p.task.id == 't1');
      final p2 = positioned.firstWhere((p) => p.task.id == 't2');

      expect(p1.colCount, equals(2));
      expect(p2.colCount, equals(2));
      expect(p1.col, isNot(equals(p2.col)));
    });

    test('three overlapping tasks distribute appropriately', () {
      final t1 = createTask('t1', 600, 120); // 10:00 - 12:00
      final t2 = createTask('t2', 630, 60);  // 10:30 - 11:30
      final t3 = createTask('t3', 660, 60);  // 11:00 - 12:00
      final positioned = layoutColumns([t1, t2, t3]);

      expect(positioned.length, equals(3));
      for (final p in positioned) {
        expect(p.colCount, equals(3));
      }
      final cols = positioned.map((p) => p.col).toSet();
      expect(cols, equals({0, 1, 2}));
    });
  });
}
