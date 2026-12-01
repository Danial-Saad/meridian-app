import '../models/domain.dart';
import '../utils/format_utils.dart';

/// How many days ahead recurring tasks are materialised. Instances are
/// ordinary [Task]s, so the planner, analytics and reminders all work on
/// them with no special cases.
const int kRecurrenceHorizonDays = 14;

class RecurrenceBatch {
  final List<Task> tasks;
  final Recurrence recurrence;
  const RecurrenceBatch(this.tasks, this.recurrence);
}

bool recurrenceMatches(Recurrence r, DateTime day) {
  switch (r.rule) {
    case 'daily':
      return true;
    case 'weekdays':
      return day.weekday >= DateTime.monday && day.weekday <= DateTime.friday;
    case 'weekly':
      return day.weekday == parseDayKey(r.startDate).weekday;
    default:
      return false;
  }
}

DateTime _addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

/// Pure function: the instances that should exist from [today] up to the
/// horizon and haven't been created yet, plus the recurrence with its
/// `generatedThrough` pointer moved forward.
///
/// The pointer is what makes this safe to call as often as you like:
/// dates at or before it are never generated again, so an instance the
/// user deleted or moved to another day does not come back.
RecurrenceBatch generateRecurringInstances(
  Recurrence r,
  DateTime today,
  String Function() newId, {
  int horizonDays = kRecurrenceHorizonDays,
}) {
  final todayDay = DateTime(today.year, today.month, today.day);
  final horizon = _addDays(todayDay, horizonDays);

  var from = _addDays(parseDayKey(r.generatedThrough), 1);
  if (from.isBefore(todayDay)) from = todayDay; // never backfill the past

  var end = horizon;
  if (r.endDate != null) {
    final e = parseDayKey(r.endDate!);
    if (e.isBefore(end)) end = e;
  }

  final out = <Task>[];
  for (var day = from; !day.isAfter(end); day = _addDays(day, 1)) {
    if (!recurrenceMatches(r, day)) continue;
    final t = r.template;
    out.add(Task(
      id: newId(),
      title: t.title,
      category: t.category,
      priority: t.priority,
      status: TaskStatus.todo,
      start: t.start,
      duration: t.duration,
      notes: t.notes,
      taskDate: dayKey(day),
      link: t.link,
      subtasks: [
        for (final s in t.subtasks) Subtask(id: newId(), title: s.title),
      ],
      seriesId: r.id,
      customCategoryId: t.customCategoryId,
    ));
  }

  final horizonKey = dayKey(horizon);
  final through = horizonKey.compareTo(r.generatedThrough) > 0
      ? horizonKey
      : r.generatedThrough;
  return RecurrenceBatch(out, r.copyWith(generatedThrough: through));
}
