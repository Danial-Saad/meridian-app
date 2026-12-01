/// A planner block as far as pushing is concerned.
class BlockSpan {
  const BlockSpan({
    required this.id,
    required this.start,
    required this.duration,
    this.locked = false,
  });

  final String id;
  final int start;
  final int duration;

  /// Completed / skipped blocks are history, not plans: they are never moved
  /// and never block the chain.
  final bool locked;
}

/// When a block is dropped (or resized) onto the blocks after it, those blocks
/// must slide later by exactly as much as they would otherwise overlap — and
/// any block *they* then run into slides too, like dominoes.
///
/// Returns `id -> new start` for every block that has to move; blocks that
/// stay put are not in the map. The moved block itself is not in it either.
///
/// Rules:
///  * only blocks that start at or after [movedStart] can be pushed (a block
///    that starts earlier is left alone, as before);
///  * the chain stops at the first block that starts at or after the end of
///    what is in front of it;
///  * nothing is pushed past [dayEnd]: if the chain reaches the end of the
///    day, the last blocks stop there (and may overlap) instead of leaving
///    the day.
Map<String, int> pushFollowing({
  required String movedId,
  required int movedStart,
  required int movedDuration,
  required List<BlockSpan> others,
  required int dayEnd,
}) {
  final candidates = others
      .where((b) => b.id != movedId && !b.locked && b.start >= movedStart)
      .toList()
    ..sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      return byStart != 0 ? byStart : a.id.compareTo(b.id);
    });

  final result = <String, int>{};
  var cursor = movedStart + movedDuration;
  for (final b in candidates) {
    if (b.start >= cursor) break; // no overlap left to resolve

    var newStart = cursor;
    if (newStart + b.duration > dayEnd) newStart = dayEnd - b.duration;
    if (newStart <= b.start) {
      // Cannot move it later (already at the end of the day): leave it.
      cursor = b.start + b.duration;
      continue;
    }
    result[b.id] = newStart;
    cursor = newStart + b.duration;
  }
  return result;
}
