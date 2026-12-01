import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/models/domain.dart';
import 'package:meridian/store/meridian_store.dart';
import 'package:meridian/utils/format_utils.dart';

void main() {
  group('Habit Stats & Adherence Calculation Tests', () {
    final now = DateTime.now();
    final today = dayKey(now);
    final yesterday = dayKey(now.subtract(const Duration(days: 1)));
    final dayBeforeYesterday = dayKey(now.subtract(const Duration(days: 2)));

    test('streak includes today when checked off today', () {
      final habit = Habit(
        id: 'h1',
        name: 'Exercise',
        emoji: '💪',
        color: '#EF4444',
        logs: {
          today: true,
          yesterday: true,
          dayBeforeYesterday: true,
        },
        createdDate: dayBeforeYesterday,
      );

      final statsList = computeHabitStatsForTesting([habit]);
      expect(statsList.first.streak, equals(3));
    });

    test('streak preserves yesterday progress if today is not yet checked off', () {
      final habit = Habit(
        id: 'h2',
        name: 'Read',
        emoji: '📚',
        color: '#3B82F6',
        logs: {
          yesterday: true,
          dayBeforeYesterday: true,
        },
        createdDate: dayBeforeYesterday,
      );

      final statsList = computeHabitStatsForTesting([habit]);
      // Should not reset to 0 just because today is still open
      expect(statsList.first.streak, equals(2));
    });

    test('streak resets to 0 if yesterday was missed', () {
      final threeDaysAgo = dayKey(now.subtract(const Duration(days: 3)));
      final habit = Habit(
        id: 'h3',
        name: 'Journal',
        emoji: '📓',
        color: '#8B5CF6',
        logs: {
          threeDaysAgo: true,
          // yesterday and today missed
        },
        createdDate: threeDaysAgo,
      );

      final statsList = computeHabitStatsForTesting([habit]);
      expect(statsList.first.streak, equals(0));
    });

    test('age-aware rate does not unfairly penalize recently created habits', () {
      // Habit created yesterday (2 days total including today) and done both days
      final habit = Habit(
        id: 'h4',
        name: 'Hydrate',
        emoji: '💧',
        color: '#06B6D4',
        logs: {
          today: true,
          yesterday: true,
        },
        createdDate: yesterday,
      );

      final statsList = computeHabitStatsForTesting([habit]);
      // Should be 100% (2 / 2), NOT 6% (2 / 30)
      expect(statsList.first.completionRate, equals(100));
      expect(statsList.first.weeklyRate, equals(100));
    });
  });
}
