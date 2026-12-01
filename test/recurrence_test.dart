import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/models/domain.dart';
import 'package:meridian/store/recurrence.dart';

void main() {
  Task template() => const Task(
        id: 'tpl',
        title: 'Gym',
        category: TaskCategory.study,
        priority: TaskPriority.medium,
        status: TaskStatus.completed,
        start: 480,
        duration: 45,
        notes: '',
        taskDate: '2026-10-01',
        subtasks: [Subtask(id: 's', title: 'Warm up', done: true)],
      );

  Recurrence rec(String rule, {String start = '2026-10-01', String? end}) =>
      Recurrence(
        id: 'r1',
        rule: rule,
        startDate: start,
        endDate: end,
        generatedThrough: start,
        template: template(),
      );

  String Function() ids() {
    var n = 0;
    return () => 'id${n++}';
  }

  // Thursday 1 Oct 2026
  final today = DateTime(2026, 10, 1);

  test('daily fills tomorrow through the 14-day horizon, not today', () {
    final b = generateRecurringInstances(rec('daily'), today, ids());
    expect(b.tasks.length, 14);
    expect(b.tasks.first.taskDate, '2026-10-02');
    expect(b.tasks.last.taskDate, '2026-10-15');
    expect(b.recurrence.generatedThrough, '2026-10-15');
  });

  test('instances start fresh: todo, subtasks reset, linked to the series', () {
    final t = generateRecurringInstances(rec('daily'), today, ids()).tasks.first;
    expect(t.status, TaskStatus.todo);
    expect(t.subtasks.single.done, isFalse);
    expect(t.seriesId, 'r1');
    expect(t.title, 'Gym');
  });

  test('weekdays skips Saturday and Sunday', () {
    final days = generateRecurringInstances(rec('weekdays'), today, ids())
        .tasks
        .map((t) => parseDayKeyForTest(t.taskDate).weekday);
    expect(days.every((d) => d >= DateTime.monday && d <= DateTime.friday),
        isTrue);
    expect(days.length, 10);
  });

  test('weekly repeats on the start date\'s weekday only', () {
    final b = generateRecurringInstances(rec('weekly'), today, ids());
    expect(b.tasks.map((t) => t.taskDate), ['2026-10-08', '2026-10-15']);
  });

  test('a second run creates nothing (deleted/moved days never come back)', () {
    final first = generateRecurringInstances(rec('daily'), today, ids());
    final again =
        generateRecurringInstances(first.recurrence, today, ids());
    expect(again.tasks, isEmpty);
  });

  test('next day only adds the newly reachable date', () {
    final first = generateRecurringInstances(rec('daily'), today, ids());
    final next = generateRecurringInstances(
        first.recurrence, DateTime(2026, 10, 2), ids());
    expect(next.tasks.map((t) => t.taskDate), ['2026-10-16']);
  });

  test('endDate is respected', () {
    final b = generateRecurringInstances(
        rec('daily', end: '2026-10-04'), today, ids());
    expect(b.tasks.map((t) => t.taskDate),
        ['2026-10-02', '2026-10-03', '2026-10-04']);
  });

  test('a start date in the past is not back-filled', () {
    final b = generateRecurringInstances(
        rec('daily', start: '2026-09-20'), today, ids());
    expect(b.tasks.first.taskDate, '2026-10-01');
  });

  test('Recurrence survives JSON and rejects malformed entries', () {
    final r = rec('weekly');
    final back = Recurrence.tryFromJson(r.toJson());
    expect(back, isNotNull);
    expect(back!.rule, 'weekly');
    expect(Recurrence.tryFromJson({'id': 'x', 'rule': 'hourly'}), isNull);
    expect(Recurrence.tryFromJson({}), isNull);
  });
}

DateTime parseDayKeyForTest(String k) {
  final p = k.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}
