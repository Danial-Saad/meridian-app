import '../models/domain.dart';
import '../utils/format_utils.dart';

/// How many days in a row (ending today) the person got something done: at
/// least one task completed or some focus time logged.
///
/// Today never breaks the run while it is still empty (it is only 9 a.m.):
/// then the count simply ends yesterday. A missed day before that ends it.
int activeStreakDays({
  required Iterable<Task> tasks,
  required Iterable<FocusLogEntry> focusLog,
  required DateTime today,
}) {
  final active = <String>{};
  for (final t in tasks) {
    if (t.status == TaskStatus.completed) active.add(t.taskDate);
  }
  for (final f in focusLog) {
    if (f.minutes > 0) {
      active.add(dayKey(DateTime.fromMillisecondsSinceEpoch(f.at)));
    }
  }

  var day = DateTime(today.year, today.month, today.day);
  if (!active.contains(dayKey(day))) day = addDays(day, -1);

  var streak = 0;
  // The cap only guards against a runaway loop on corrupted data.
  while (streak < 3650 && active.contains(dayKey(day))) {
    streak++;
    day = addDays(day, -1);
  }
  return streak;
}
