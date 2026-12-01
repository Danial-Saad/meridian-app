import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/models/domain.dart';
import 'package:meridian/store/meridian_store.dart';
import 'package:meridian/utils/format_utils.dart';

Habit _habit(Map<String, bool> logs, {String created = '2020-01-01'}) => Habit(
      id: 'h',
      name: 'Read',
      emoji: '📚',
      color: '#2196F3',
      logs: logs,
      createdDate: created,
    );

void main() {
  test('best streak is counted across month and year boundaries', () {
    final stats = computeHabitStatsForTesting([
      _habit({
        '2025-12-30': true,
        '2025-12-31': true,
        '2026-01-01': true,
        '2026-01-02': true,
        '2026-01-05': true, // a gap, then a shorter run
      })
    ]).single;
    expect(stats.best, 4);
  });

  test('a habit done on each of the last 30 days has a 30-day streak and 100%',
      () {
    final today = DateTime.now();
    final logs = {
      for (var i = 0; i < 30; i++)
        dayKey(addDays(DateTime(today.year, today.month, today.day), -i)): true,
    };
    final stats = computeHabitStatsForTesting([_habit(logs)]).single;

    expect(stats.streak, 30);
    expect(stats.completionRate, 100);
    expect(stats.last30, hasLength(30));
    expect(stats.last30.every((done) => done), isTrue,
        reason: 'no day may be skipped or repeated in the 30-day window');
  });

  test('a habit created today and done today is 100%, not 1/30', () {
    final now = DateTime.now();
    final key = dayKey(now);
    final stats =
        computeHabitStatsForTesting([_habit({key: true}, created: key)]).single;
    expect(stats.completionRate, 100);
    expect(stats.monthlyWindowDays, 1);
  });
}
