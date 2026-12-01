import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/models/domain.dart';
import 'package:meridian/store/habit_math.dart';
import 'package:meridian/utils/format_utils.dart';

/// The Analytics "Average Habit Consistency" figure: one rate pooled over all
/// habits, built from the same per-habit rule the Habits screen uses.
void main() {
  DateTime today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  DateTime daysAgo(int n) => addDays(today(), -n);
  String key(int n) => dayKey(daysAgo(n));

  Habit habit(Iterable<int> doneAgo, {required int createdAgo}) => Habit(
        id: 'h$createdAgo',
        name: 'Habit',
        emoji: '📚',
        color: '#2196F3',
        logs: {for (final n in doneAgo) key(n): true},
        createdDate: key(createdAgo),
      );

  HabitRate pooled(List<Habit> habits, {required int windowDays}) =>
      pooledHabitRate(
        habits: habits,
        today: today(),
        from: daysAgo(windowDays - 1),
        to: today(),
      );

  test('no habits: nothing counts', () {
    final r = pooled(const [], windowDays: 7);
    expect(r.isEmpty, isTrue);
    expect(r.percent, 0);
  });

  test('a perfect week, today included, is 100%', () {
    final r = pooled([habit([0, 1, 2, 3, 4, 5, 6], createdAgo: 20)],
        windowDays: 7);
    expect(r.done, 7);
    expect(r.window, 7);
    expect(r.percent, 100);
  });

  test('an unfinished today is neither a hit nor a miss', () {
    // Done every day up to yesterday, today still open: 6 of 6, not 6 of 7.
    final r = pooled([habit([1, 2, 3, 4, 5, 6], createdAgo: 20)],
        windowDays: 7);
    expect(r.done, 6);
    expect(r.window, 6);
    expect(r.percent, 100);
  });

  test('days before a habit existed are not held against it', () {
    final r = pooled([habit([0, 1, 2], createdAgo: 2)], windowDays: 28);
    expect(r.done, 3);
    expect(r.window, 3);
    expect(r.percent, 100);
  });

  test('a missed day counts against the habit', () {
    // Created 5 days ago; yesterday missed; today done: 5 of 6 days.
    final r = pooled([habit([0, 2, 3, 4, 5], createdAgo: 5)], windowDays: 7);
    expect(r.done, 5);
    expect(r.window, 6);
    expect(r.percent, 83);
  });

  test('pools hits over days rather than averaging percentages', () {
    // A: 11 of 11 days. B: 1 of 4 days (created 3 days ago, only today done).
    // Pooled 12 of 15 = 80%. Averaging the two percentages would give 63%.
    final r = pooled([
      habit([for (var i = 0; i <= 10; i++) i], createdAgo: 10),
      habit([0], createdAgo: 3),
    ], windowDays: 28);
    expect(r.done, 12);
    expect(r.window, 15);
    expect(r.percent, 80);
  });
}
