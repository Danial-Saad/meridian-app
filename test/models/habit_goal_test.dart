import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/models/domain.dart';
import 'package:meridian/store/habit_math.dart';
import 'package:meridian/utils/format_utils.dart';

/// The optional duration goal ("keep this habit for 90 days"): how it is
/// stored, read back defensively, edited, and turned into "Day X of N".
void main() {
  DateTime today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  String key(int daysAgo) => dayKey(addDays(today(), -daysAgo));

  Habit base({String? goalStart, int? goalDays}) => Habit(
        id: 'h',
        name: 'Read',
        emoji: '📚',
        color: '#2196F3',
        logs: const {},
        createdDate: '2026-01-01',
        goalStart: goalStart,
        goalDays: goalDays,
      );

  Map<String, dynamic> json(Map<String, dynamic> extra) => {
        'id': 'h',
        'name': 'Read',
        'emoji': '📚',
        'color': '#2196F3',
        'logs': <String, dynamic>{},
        'createdDate': '2026-01-01',
        ...extra,
      };

  group('Habit goal storage', () {
    test('a habit without a goal writes no goal keys', () {
      final j = base().toJson();
      expect(j.containsKey('goalStart'), isFalse);
      expect(j.containsKey('goalDays'), isFalse);
    });

    test('a goal survives a round trip', () {
      final restored =
          Habit.fromJson(base(goalStart: '2026-10-20', goalDays: 90).toJson());
      expect(restored.goalStart, '2026-10-20');
      expect(restored.goalDays, 90);
    });

    test('a habit saved before goals existed reads as "no goal"', () {
      final h = Habit.fromJson(json({}));
      expect(h.goalStart, isNull);
      expect(h.goalDays, isNull);
    });

    test('a whole number stored as a double is accepted', () {
      final h = Habit.fromJson(json({'goalStart': '2026-10-20', 'goalDays': 90.0}));
      expect(h.goalDays, 90);
    });

    test('a half-written or invalid goal becomes "no goal", never a crash', () {
      final bad = <Map<String, dynamic>>[
        {'goalStart': '2026-10-20'}, // days missing
        {'goalDays': 90}, // start missing
        {'goalStart': '2026-10-20', 'goalDays': 0},
        {'goalStart': '2026-10-20', 'goalDays': -5},
        {'goalStart': '2026-10-20', 'goalDays': 366},
        {'goalStart': '2026-10-20', 'goalDays': '90'}, // wrong type
        {'goalStart': 'next week', 'goalDays': 90}, // not a day-key
        {'goalStart': 20261020, 'goalDays': 90}, // wrong type
      ];
      for (final extra in bad) {
        final h = Habit.fromJson(json(extra));
        expect([h.goalStart, h.goalDays], [null, null], reason: '$extra');
      }
    });

    test('the boundary lengths 1 and 365 are valid', () {
      expect(Habit.fromJson(json({'goalStart': '2026-10-20', 'goalDays': 1})).goalDays,
          1);
      expect(Habit.fromJson(json({'goalStart': '2026-10-20', 'goalDays': 365})).goalDays,
          365);
    });
  });

  group('Habit.copyWith goal fields', () {
    test('leaving them out keeps the goal', () {
      final h = base(goalStart: '2026-10-20', goalDays: 90).copyWith(name: 'x');
      expect(h.goalStart, '2026-10-20');
      expect(h.goalDays, 90);
    });

    test('passing null removes the goal', () {
      final h = base(goalStart: '2026-10-20', goalDays: 90)
          .copyWith(goalStart: null, goalDays: null);
      expect(h.goalStart, isNull);
      expect(h.goalDays, isNull);
    });

    test('passing values sets or replaces the goal', () {
      final h = base(goalStart: '2026-10-20', goalDays: 90)
          .copyWith(goalStart: '2026-11-01', goalDays: 30);
      expect(h.goalStart, '2026-11-01');
      expect(h.goalDays, 30);
    });

    test('changing the goal never touches logs or the creation date', () {
      final original = base().copyWith(logs: {'2026-02-01': true});
      final h = original.copyWith(goalStart: '2026-10-20', goalDays: 90);
      expect(h.logs, original.logs);
      expect(h.createdDate, original.createdDate);
    });
  });

  group('habitGoalProgress', () {
    test('no goal gives null', () {
      expect(habitGoalProgress(base(), today()), isNull);
    });

    test('before the start date it has not started', () {
      final p = habitGoalProgress(
          base(goalStart: dayKey(addDays(today(), 5)), goalDays: 30), today())!;
      expect(p.phase, HabitGoalPhase.notStarted);
      expect(p.dayNumber, 0);
      expect(p.fraction, 0);
      expect(p.totalDays, 30);
    });

    test('starting today is day 1', () {
      final p = habitGoalProgress(
          base(goalStart: key(0), goalDays: 90), today())!;
      expect(p.phase, HabitGoalPhase.running);
      expect(p.dayNumber, 1);
    });

    test('33 days after the start is day 34 of 90', () {
      final p = habitGoalProgress(
          base(goalStart: key(33), goalDays: 90), today())!;
      expect(p.phase, HabitGoalPhase.running);
      expect(p.dayNumber, 34);
      expect(p.fraction, closeTo(34 / 90, 1e-9));
      expect(dayKey(p.end), dayKey(addDays(today(), 56)));
    });

    test('the last day is still running; the day after is reached', () {
      final last = habitGoalProgress(
          base(goalStart: key(89), goalDays: 90), today())!;
      expect(last.phase, HabitGoalPhase.running);
      expect(last.dayNumber, 90);
      expect(last.fraction, 1);

      final over = habitGoalProgress(
          base(goalStart: key(90), goalDays: 90), today())!;
      expect(over.phase, HabitGoalPhase.reached);
      expect(over.dayNumber, 90);
      expect(over.fraction, 1);
    });

    test('a long-finished goal stays reached', () {
      final p = habitGoalProgress(
          base(goalStart: key(400), goalDays: 30), today())!;
      expect(p.phase, HabitGoalPhase.reached);
    });
  });
}
