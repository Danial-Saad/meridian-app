import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/utils/format_utils.dart';

/// Calendar-day arithmetic. These hold in every time zone; in one with
/// daylight saving they are exactly the cases the old `Duration(days: n)`
/// code got wrong (a 23-hour or 25-hour day).
void main() {
  group('addDays', () {
    test('moves by calendar days and keeps the wall-clock time', () {
      final d = addDays(DateTime(2026, 3, 28, 0, 30), -1);
      expect([d.year, d.month, d.day, d.hour, d.minute], [2026, 3, 27, 0, 30]);
    });

    test('crosses month and year boundaries', () {
      expect(dayKey(addDays(DateTime(2026, 3, 1), -1)), '2026-02-28');
      expect(dayKey(addDays(DateTime(2026, 1, 1), -1)), '2025-12-31');
      expect(dayKey(addDays(DateTime(2025, 12, 31), 1)), '2026-01-01');
    });

    test('every one of 400 consecutive days is a distinct, adjacent date', () {
      final start = DateTime(2025, 1, 1);
      String? previous;
      final seen = <String>{};
      for (var i = 0; i < 400; i++) {
        final key = dayKey(addDays(start, i));
        expect(seen.add(key), isTrue, reason: '$key repeated at i=$i');
        if (previous != null) {
          expect(daysBetween(parseDayKey(previous), parseDayKey(key)), 1);
        }
        previous = key;
      }
    });

    test('walking back 30 days from midnight never repeats or skips a day', () {
      final today = DateTime(2026, 3, 29);
      final keys = [
        for (var i = 29; i >= 0; i--) dayKey(addDays(today, -i)),
      ];
      expect(keys.toSet(), hasLength(30));
    });
  });

  group('daysBetween', () {
    test('counts calendar days, ignoring the time of day', () {
      expect(daysBetween(DateTime(2026, 3, 27, 23, 59), DateTime(2026, 3, 28, 0, 1)), 1);
      expect(daysBetween(DateTime(2026, 3, 28, 8), DateTime(2026, 3, 28, 20)), 0);
    });

    test('is negative when the second date is earlier', () {
      expect(daysBetween(DateTime(2026, 3, 28), DateTime(2026, 3, 25)), -3);
    });

    test('spans a whole year', () {
      expect(daysBetween(DateTime(2026, 1, 1), DateTime(2027, 1, 1)), 365);
      expect(daysBetween(DateTime(2024, 1, 1), DateTime(2025, 1, 1)), 366);
    });
  });
}
