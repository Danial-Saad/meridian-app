import 'block_push.dart' show BlockSpan;

/// Minutes in a day.
const int kMinutesPerDay = 24 * 60;

/// How long a task from [startMin] to [endMin] (minutes since midnight) lasts.
///
/// An end *after* the start is the same day (17:00 -> 19:15 is 135). An end
/// *before* the start means the next day (23:00 -> 01:00 is 120). The same time
/// twice is not a task: 0.
int minutesBetween(int startMin, int endMin) {
  if (endMin == startMin) return 0;
  return endMin > startMin
      ? endMin - startMin
      : endMin + kMinutesPerDay - startMin;
}

/// Whether [aStart, aStart + aDuration) and [bStart, bStart + bDuration) share
/// any minute. Touching (one ends exactly when the other starts) is fine.
bool spansOverlap(int aStart, int aDuration, int bStart, int bDuration) =>
    aStart < bStart + bDuration && bStart < aStart + aDuration;

List<BlockSpan> _active(List<BlockSpan> blocks, String? ignoreId) => [
      for (final b in blocks)
        if (!b.locked && b.id != ignoreId) b,
    ]..sort((a, b) {
        final byStart = a.start.compareTo(b.start);
        return byStart != 0 ? byStart : a.id.compareTo(b.id);
      });

/// The blocks in [others] that are still running at some point between [start]
/// and [start] + [duration], earliest first. Completed / skipped blocks
/// ([BlockSpan.locked]) are history and never in the way; [ignoreId] is the
/// block being edited itself.
List<BlockSpan> blocksInTheWay({
  required int start,
  required int duration,
  required List<BlockSpan> others,
  String? ignoreId,
}) =>
    [
      for (final b in _active(others, ignoreId))
        if (spansOverlap(start, duration, b.start, b.duration)) b,
    ];

/// The earliest start at or after [from] where a block of [duration] fits
/// without running into any of [others]; null when there is no such room before
/// [dayEnd].
int? firstFreeStart({
  required int from,
  required int duration,
  required List<BlockSpan> others,
  String? ignoreId,
  int dayEnd = kMinutesPerDay,
}) {
  var s = from;
  for (final b in _active(others, ignoreId)) {
    if (b.start + b.duration <= s) continue; // already over by then
    if (s + duration <= b.start) break; // fits before this one (and all later)
    s = b.start + b.duration; // wait until it is over
  }
  return s + duration <= dayEnd ? s : null;
}

/// A block dropped at [start] must not *begin* while an earlier block is still
/// running: if it would, it starts when that block ends instead (repeating if
/// that lands inside another one). Returns [start] unchanged when nothing is
/// running then, or when the moved block would no longer fit before [dayEnd].
int startAfterRunningBlocks({
  required String movedId,
  required int start,
  required int duration,
  required List<BlockSpan> others,
  required int dayEnd,
}) {
  var s = start;
  var changed = true;
  var guard = 0;
  while (changed && guard++ <= others.length) {
    changed = false;
    for (final b in others) {
      if (b.id == movedId || b.locked) continue;
      if (b.start < s && b.start + b.duration > s) {
        s = b.start + b.duration;
        changed = true;
      }
    }
  }
  return s + duration <= dayEnd ? s : start;
}

/// Whether any two blocks that are still planned run at the same time.
bool hasOverlaps(List<BlockSpan> blocks) {
  var cursor = 0;
  for (final b in _active(blocks, null)) {
    if (b.start < cursor) return true;
    final end = b.start + b.duration;
    if (end > cursor) cursor = end;
  }
  return false;
}

/// Slides blocks later, in order, until none starts while an earlier one is
/// still running. Returns `id -> new start` for the blocks that move. Blocks
/// are never moved earlier and never past [dayEnd] (the last ones may then
/// still overlap, as with [pushFollowing]).
Map<String, int> resolveOverlaps(List<BlockSpan> blocks, {required int dayEnd}) {
  final moves = <String, int>{};
  var cursor = 0;
  for (final b in _active(blocks, null)) {
    var s = b.start;
    if (s < cursor) {
      s = cursor;
      if (s + b.duration > dayEnd) s = dayEnd - b.duration;
      if (s < b.start) s = b.start;
    }
    if (s != b.start) moves[b.id] = s;
    final end = s + b.duration;
    if (end > cursor) cursor = end;
  }
  return moves;
}
