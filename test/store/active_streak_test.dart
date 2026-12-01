import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/models/domain.dart';
import 'package:meridian/store/active_streak.dart';

Task done(String date, {TaskStatus status = TaskStatus.completed}) => Task(
      id: 't-$date-${status.name}',
      title: 'x',
      category: TaskCategory.work,
      priority: TaskPriority.medium,
      status: status,
      start: 540,
      duration: 30,
      notes: '',
      taskDate: date,
    );

int at(int y, int m, int d, [int h = 12]) =>
    DateTime(y, m, d, h).millisecondsSinceEpoch;

void main() {
  final today = DateTime(2026, 11, 18, 21);

  test('nothing done: no streak', () {
    expect(activeStreakDays(tasks: const [], focusLog: const [], today: today), 0);
  });

  test('today only', () {
    expect(
      activeStreakDays(tasks: [done('2026-11-18')], focusLog: const [], today: today),
      1,
    );
  });

  test('consecutive days count, a gap ends the run', () {
    final tasks = [
      done('2026-11-18'),
      done('2026-11-17'),
      done('2026-11-16'),
      // 15th missing
      done('2026-11-14'),
      done('2026-11-13'),
    ];
    expect(activeStreakDays(tasks: tasks, focusLog: const [], today: today), 3);
  });

  test('an empty today does not break a run that ended yesterday', () {
    final tasks = [done('2026-11-17'), done('2026-11-16')];
    expect(activeStreakDays(tasks: tasks, focusLog: const [], today: today), 2);
  });

  test('but two empty days do', () {
    expect(
      activeStreakDays(tasks: [done('2026-11-16')], focusLog: const [], today: today),
      0,
    );
  });

  test('focus time alone keeps a day active', () {
    final log = [
      FocusLogEntry(taskId: null, minutes: 25, at: at(2026, 11, 18)),
      FocusLogEntry(taskId: null, minutes: 25, at: at(2026, 11, 17)),
    ];
    expect(activeStreakDays(tasks: const [], focusLog: log, today: today), 2);
  });

  test('a day mixing a task and focus time counts once', () {
    final log = [FocusLogEntry(taskId: null, minutes: 40, at: at(2026, 11, 18))];
    expect(activeStreakDays(tasks: [done('2026-11-18')], focusLog: log, today: today), 1);
  });

  test('skipped / unfinished tasks and zero-minute sessions do not count', () {
    final tasks = [
      done('2026-11-18', status: TaskStatus.skipped),
      done('2026-11-17', status: TaskStatus.todo),
    ];
    final log = [FocusLogEntry(taskId: null, minutes: 0, at: at(2026, 11, 18))];
    expect(activeStreakDays(tasks: tasks, focusLog: log, today: today), 0);
  });

  test('crosses a month and a year boundary', () {
    final tasks = [done('2026-01-02'), done('2026-01-01'), done('2025-12-31'), done('2025-12-30')];
    expect(
      activeStreakDays(tasks: tasks, focusLog: const [], today: DateTime(2026, 1, 2, 8)),
      4,
    );
  });
}
