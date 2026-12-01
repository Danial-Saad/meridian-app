import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/services/notification_service.dart';

void main() {
  group('scheduled session-end alerts', () {
    test('each session type has its own id', () {
      expect(NotificationService.sessionEndId(MeridianNotificationType.focusComplete),
          NotificationService.idFocusEndScheduled);
      expect(NotificationService.sessionEndId(MeridianNotificationType.breakComplete),
          NotificationService.idBreakEndScheduled);
      expect(NotificationService.idFocusEndScheduled,
          isNot(NotificationService.idBreakEndScheduled));
    });

    test('they never share an id with the live alerts or the daily reminders', () {
      // Cancelling a scheduled alert by id also clears a delivered one, so a
      // shared id would wipe the notification show() has just posted.
      final live = {
        NotificationService.idFocusComplete,
        NotificationService.idBreakComplete,
        NotificationService.idDailyMorning,
        NotificationService.idDailyEvening,
      };
      expect(live.contains(NotificationService.idFocusEndScheduled), isFalse);
      expect(live.contains(NotificationService.idBreakEndScheduled), isFalse);
    });

    test('they stay below the range used for task and habit reminders', () {
      expect(NotificationService.idFocusEndScheduled, lessThan(10000000));
      expect(NotificationService.idBreakEndScheduled, lessThan(10000000));
    });

    test('scheduling and cancelling do nothing, and never throw, before init', () async {
      await NotificationService.scheduleSessionEnd(
        at: DateTime.now().add(const Duration(minutes: 25)),
        title: 'Focus complete',
        body: 'Nice work',
        type: MeridianNotificationType.focusComplete,
      );
      await NotificationService.cancelSessionEnd();
    });
  });
}
