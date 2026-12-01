import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/services/notification_service.dart';

void main() {
  group('NotificationService Tests', () {
    test('stableHash is deterministic and stable', () {
      final hash1 = NotificationService.stableHash('task-abc-123');
      final hash2 = NotificationService.stableHash('task-abc-123');
      expect(hash1, equals(hash2));
      expect(hash1, isNonNegative);

      // Verify that differing inputs produce differing hashes
      final hash3 = NotificationService.stableHash('task-abc-124');
      expect(hash1, isNot(equals(hash3)));
    });

    test('singleton notification IDs are distinct positive constants', () {
      final singletonIds = {
        NotificationService.idFocusComplete,
        NotificationService.idBreakComplete,
        NotificationService.idDailyMorning,
        NotificationService.idDailyEvening,
      };
      expect(singletonIds.length, equals(4));
      for (final id in singletonIds) {
        expect(id, greaterThanOrEqualTo(1));
        expect(id, lessThan(10));
      }
    });

    test('task and habit notification IDs never overlap', () {
      const sampleIds = [
        'a1b2c3d4',
        'e5f6g7h8',
        'task_001',
        'habit_100',
        'some-random-id-999',
      ];

      for (final id in sampleIds) {
        final taskId = NotificationService.taskNotificationId(id);
        final habitId = NotificationService.habitNotificationId(id);

        // Task range: [10,000,000, 510,000,000)
        expect(taskId, greaterThanOrEqualTo(10000000));
        expect(taskId, lessThan(510000000));

        // Habit range: [600,000,000, 1,100,000,000)
        expect(habitId, greaterThanOrEqualTo(600000000));
        expect(habitId, lessThan(1100000000));

        // Task and habit IDs can never collide
        expect(taskId, isNot(equals(habitId)));
      }
    });
  });
}
