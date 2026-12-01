import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/models/domain.dart';
import 'package:meridian/store/habit_math.dart';
import 'package:meridian/store/meridian_store.dart';
import 'package:meridian/utils/format_utils.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Habit day states, the shared completion-rate rule (an unlogged TODAY is
/// neither a hit nor a miss), and fixing past days through the store.
///
/// Dates are relative to "now" (`daysAgo`), like the other habit tests.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  DateTime today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  DateTime daysAgo(int n) => addDays(today(), -n);
  String key(int n) => dayKey(daysAgo(n));
  Map<String, bool> logsFor(Iterable<int> ago) => {
        for (final n in ago) key(n): true,
      };
  // Inclusive "a..b days ago" range of ints.
  List<int> span(int a, int b) => [for (var i = a; i <= b; i++) i];

  Habit habit(Map<String, bool> logs, {required int createdAgo}) => Habit(
        id: 'h',
        name: 'Read',
        emoji: '📚',
        color: '#2196F3',
        logs: logs,
        createdDate: key(createdAgo),
      );

  group('habitDayState', () {
    test('a logged day is done', () {
      expect(
          habitDayState(
              logs: logsFor([3]),
              createdDate: key(10),
              day: daysAgo(3),
              today: today()),
          HabitDayState.done);
    });

    test('an unlogged day from creation up to yesterday is missed', () {
      for (final ago in [1, 3, 10]) {
        expect(
            habitDayState(
                logs: const {},
                createdDate: key(10),
                day: daysAgo(ago),
                today: today()),
            HabitDayState.missed,
            reason: '$ago days ago');
      }
    });

    test('today is open until it is logged, then done', () {
      expect(
          habitDayState(
              logs: const {},
              createdDate: key(5),
              day: today(),
              today: today()),
          HabitDayState.open);
      expect(
          habitDayState(
              logs: logsFor([0]),
              createdDate: key(5),
              day: today(),
              today: today()),
          HabitDayState.done);
    });

    test('days before the habit existed and days in the future are locked', () {
      expect(
          habitDayState(
              logs: const {},
              createdDate: key(5),
              day: daysAgo(10),
              today: today()),
          HabitDayState.beforeStart);
      expect(
          habitDayState(
              logs: const {},
              createdDate: key(5),
              day: daysAgo(-1),
              today: today()),
          HabitDayState.future);
      expect(habitDayIsEditable(HabitDayState.beforeStart), isFalse);
      expect(habitDayIsEditable(HabitDayState.future), isFalse);
      expect(habitDayIsEditable(HabitDayState.done), isTrue);
      expect(habitDayIsEditable(HabitDayState.missed), isTrue);
      expect(habitDayIsEditable(HabitDayState.open), isTrue);
    });

    test('a creation date in the future is treated as today', () {
      // e.g. the phone clock was moved back after the habit was created.
      expect(
          habitDayState(
              logs: const {},
              createdDate: key(-3),
              day: today(),
              today: today()),
          HabitDayState.open);
      expect(
          habitDayState(
              logs: const {},
              createdDate: key(-3),
              day: daysAgo(1),
              today: today()),
          HabitDayState.beforeStart);
    });
  });

  group('habitRateForRange', () {
    HabitRate last30(Map<String, bool> logs, int createdAgo) =>
        habitRateForRange(
            logs: logs,
            createdDate: key(createdAgo),
            today: today(),
            from: daysAgo(29),
            to: today());

    test('an open today is left out: a perfect old habit reads 100%', () {
      final r = last30(logsFor(span(1, 29)), 60);
      expect(r.done, 29);
      expect(r.window, 29);
      expect(r.percent, 100);
    });

    test('once today is done it counts', () {
      final r = last30(logsFor(span(0, 29)), 60);
      expect(r.done, 30);
      expect(r.window, 30);
      expect(r.percent, 100);
    });

    test('a miss yesterday costs 97% either way', () {
      // today done, yesterday missed: 29 of 30
      final withToday = last30(logsFor([0, ...span(2, 29)]), 60);
      expect([withToday.done, withToday.window, withToday.percent],
          [29, 30, 97]);
      // today still open, yesterday missed: 28 of 29
      final todayOpen = last30(logsFor(span(2, 29)), 60);
      expect([todayOpen.done, todayOpen.window, todayOpen.percent],
          [28, 29, 97]);
    });

    test('days before the habit existed are not counted', () {
      // created 3 days ago, done on each of them, today still open
      final r = last30(logsFor(span(1, 3)), 3);
      expect([r.done, r.window, r.percent], [3, 3, 100]);
      // created 20 days ago, only the last 7 days done, today done
      final partial = last30(logsFor(span(0, 6)), 20);
      expect([partial.done, partial.window, partial.percent], [7, 21, 33]);
    });

    test('a habit created today and not done yet has nothing to count', () {
      final r = last30(const {}, 0);
      expect(r.window, 0);
      expect(r.isEmpty, isTrue);
      expect(r.percent, 0);
      expect(r.missed, 0);
    });

    test('a habit created today and done is 1 of 1', () {
      final r = last30(logsFor([0]), 0);
      expect([r.done, r.window, r.percent], [1, 1, 100]);
    });

    test('a past range never applies the open-today rule', () {
      final r = habitRateForRange(
          logs: logsFor([12, 15, 19]),
          createdDate: key(60),
          today: today(),
          from: daysAgo(20),
          to: daysAgo(10));
      expect([r.done, r.window], [3, 11]);
    });

    test('ranges entirely before creation or in the future are empty', () {
      final before = habitRateForRange(
          logs: const {},
          createdDate: key(5),
          today: today(),
          from: daysAgo(20),
          to: daysAgo(10));
      expect(before.isEmpty, isTrue);
      final future = habitRateForRange(
          logs: const {},
          createdDate: key(5),
          today: today(),
          from: daysAgo(-5),
          to: daysAgo(-1));
      expect(future.isEmpty, isTrue);
    });

    test('percent rounds half up', () {
      expect(const HabitRate(done: 1, window: 8).percent, 13); // 12.5
      expect(const HabitRate(done: 2, window: 3).percent, 67);
    });
  });

  group('habit stats use the shared rule', () {
    test('a perfect habit is 100% in the morning, before today is done', () {
      final s = computeHabitStatsForTesting(
          [habit(logsFor(span(1, 29)), createdAgo: 60)]).single;
      expect(s.completionRate, 100);
      expect(s.monthlyCompletedDays, 29);
      expect(s.monthlyWindowDays, 29);
      expect(s.weeklyRate, 100);
      expect(s.weeklyWindowDays, 6);
      expect(s.missedThisMonth, 0);
      expect(s.streak, 29, reason: 'the streak already ignored an open today');
      expect(s.last30, hasLength(30));
      expect(s.last30.last, isFalse);
    });

    test('a 3-day-old habit done every day is 100%, not 75%', () {
      final s = computeHabitStatsForTesting(
          [habit(logsFor(span(1, 3)), createdAgo: 3)]).single;
      expect(s.completionRate, 100);
      expect(s.monthlyWindowDays, 3);
      expect(s.weeklyWindowDays, 3);
    });

    test('a habit created today and untouched shows 0% and no misses', () {
      final s = computeHabitStatsForTesting(
          [habit(const {}, createdAgo: 0)]).single;
      expect(s.completionRate, 0);
      expect(s.monthlyWindowDays, 0);
      expect(s.missedThisMonth, 0);
      expect(s.missedThisWeek, 0);
    });

    test('a missed yesterday shows up in the weekly numbers', () {
      final s = computeHabitStatsForTesting(
          [habit(logsFor([0, ...span(2, 29)]), createdAgo: 60)]).single;
      expect(s.completionRate, 97);
      expect(s.weeklyCompletedDays, 6);
      expect(s.weeklyWindowDays, 7);
      expect(s.weeklyRate, 86);
      expect(s.missedThisWeek, 1);
    });
  });

  group('MeridianStore.toggleHabitDay', () {
    late MeridianStore store;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      store = MeridianStore();
      await store.init();
    });

    tearDown(() => store.dispose());

    String addHabitCreated(int createdAgo) {
      store.addHabit(NewHabit(
        name: 'Read',
        emoji: '📚',
        color: '#2196F3',
        createdDate: key(createdAgo),
      ));
      return store.rawData.habits.single.id;
    }

    Map<String, bool> logsOf(String id) =>
        store.rawData.habits.firstWhere((h) => h.id == id).logs;

    test('flips a missed day to done and back', () {
      final id = addHabitCreated(5);
      store.toggleHabitDay(id, daysAgo(3));
      expect(logsOf(id).containsKey(key(3)), isTrue);
      store.toggleHabitDay(id, daysAgo(3));
      expect(logsOf(id).containsKey(key(3)), isFalse);
    });

    test('fixing a missed day repairs the streak', () {
      final id = addHabitCreated(5);
      for (final ago in [5, 4, 2, 1]) {
        store.toggleHabitDay(id, daysAgo(ago));
      }
      expect(store.habits.single.streak, 2, reason: 'day 3 ago is missing');
      store.toggleHabitDay(id, daysAgo(3));
      expect(store.habits.single.streak, 5);
      expect(store.habits.single.best, 5);
    });

    test('today can be flipped from the calendar too', () {
      final id = addHabitCreated(2);
      store.toggleHabitDay(id, today());
      expect(logsOf(id).containsKey(key(0)), isTrue);
    });

    test('days before the habit existed and future days are ignored', () {
      final id = addHabitCreated(5);
      var notifications = 0;
      store.addListener(() => notifications++);
      store.toggleHabitDay(id, daysAgo(10));
      store.toggleHabitDay(id, daysAgo(-1));
      expect(logsOf(id), isEmpty);
      expect(notifications, 0);
    });

    test('an existing log before the creation day can still be removed', () {
      final id = addHabitCreated(5);
      store.updateHabit(id, (h) => h.copyWith(logs: logsFor([10])));
      store.toggleHabitDay(id, daysAgo(10));
      expect(logsOf(id), isEmpty);
    });

    test('an unknown habit id changes nothing', () {
      addHabitCreated(5);
      var notifications = 0;
      store.addListener(() => notifications++);
      store.toggleHabitDay('nope', daysAgo(1));
      expect(notifications, 0);
    });

    test('toggling a day does not raise a toast', () {
      final id = addHabitCreated(5);
      store.dismissToast(); // clear the "habit added" toast
      store.toggleHabitDay(id, daysAgo(2));
      expect(store.toast, isNull);
    });
  });

  group('MeridianStore.refreshIfDayChanged', () {
    test('does nothing on the same day', () async {
      SharedPreferences.setMockInitialValues({});
      final store = MeridianStore();
      await store.init();
      var notifications = 0;
      store.addListener(() => notifications++);
      store.refreshIfDayChanged();
      store.refreshIfDayChanged();
      expect(notifications, 0);
      store.dispose();
    });
  });
}
