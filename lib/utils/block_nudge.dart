/// Result of moving or resizing a planner block by one step.
class BlockTimes {
  const BlockTimes(this.start, this.duration);
  final int start;
  final int duration;

  @override
  bool operator ==(Object other) =>
      other is BlockTimes && other.start == start && other.duration == duration;

  @override
  int get hashCode => Object.hash(start, duration);

  @override
  String toString() => 'BlockTimes($start, $duration)';
}

/// Moves a block by [startDelta] minutes or changes its length by
/// [durationDelta], staying inside the day.
///
/// The Planner's drag/resize gestures are long-press-and-drag only, which a
/// screen-reader user cannot perform. This is what their accessibility
/// actions ("Move earlier", "Make longer"...) call instead, so every
/// outcome the gestures allow is reachable without dragging.
///
/// * start is kept within [dayStart, dayEnd - duration]
/// * duration is kept within [minDuration, dayEnd - start]
BlockTimes nudgeBlock({
  required int start,
  required int duration,
  int startDelta = 0,
  int durationDelta = 0,
  required int dayStart,
  required int dayEnd,
  required int minDuration,
}) {
  int clamp(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);

  final newDuration = durationDelta == 0
      ? duration
      : clamp(duration + durationDelta, minDuration, dayEnd - start);
  final newStart = startDelta == 0
      ? start
      : clamp(start + startDelta, dayStart, dayEnd - newDuration);
  return BlockTimes(newStart, newDuration);
}
