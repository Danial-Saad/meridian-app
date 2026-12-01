import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/utils/block_push.dart';

const _dayEnd = 24 * 60;

BlockSpan _b(String id, int start, int duration, {bool locked = false}) =>
    BlockSpan(id: id, start: start, duration: duration, locked: locked);

Map<String, int> _push(int start, int duration, List<BlockSpan> others,
        {String moved = 'm', int dayEnd = _dayEnd}) =>
    pushFollowing(
      movedId: moved,
      movedStart: start,
      movedDuration: duration,
      others: others,
      dayEnd: dayEnd,
    );

void main() {
  test('a block dropped on the next one pushes it to start right after', () {
    // m moves to 10:30-11:30; B was 11:00-12:00.
    final r = _push(10 * 60 + 30, 60, [_b('B', 11 * 60, 60)]);
    expect(r, {'B': 11 * 60 + 30});
  });

  test('the push cascades: a block pushed into the next pushes it too', () {
    // m 10:00-11:30; B 11:00-12:00 -> 11:30-12:30; C 12:00-13:00 -> 12:30.
    final r = _push(10 * 60, 90, [
      _b('B', 11 * 60, 60),
      _b('C', 12 * 60, 60),
    ]);
    expect(r, {'B': 11 * 60 + 30, 'C': 12 * 60 + 30});
  });

  test('the chain stops where there is already a gap', () {
    final r = _push(10 * 60, 90, [
      _b('B', 11 * 60, 60), // pushed to 11:30-12:30
      _b('C', 15 * 60, 60), // far away, untouched
    ]);
    expect(r.keys, ['B']);
  });

  test('a block that does not overlap is not moved', () {
    expect(_push(10 * 60, 60, [_b('B', 11 * 60, 60)]), isEmpty);
    expect(_push(10 * 60, 60, [_b('B', 12 * 60, 60)]), isEmpty);
  });

  test('blocks that start before the moved block are left alone', () {
    // Z 9:30-10:30 overlaps m (10:00-11:00) but starts earlier.
    expect(_push(10 * 60, 60, [_b('Z', 9 * 60 + 30, 60)]), isEmpty);
  });

  test('a block starting at the same time is pushed after the moved one', () {
    final r = _push(10 * 60, 60, [_b('B', 10 * 60, 30)]);
    expect(r, {'B': 11 * 60});
  });

  test('resizing longer pushes the following blocks by the extra amount', () {
    // m stays at 10:00 but grows to 90 min; B 11:00 -> 11:30.
    expect(_push(10 * 60, 90, [_b('B', 11 * 60, 45)]), {'B': 11 * 60 + 30});
  });

  test('completed or skipped blocks are never moved and never in the way',
      () {
    final r = _push(10 * 60, 90, [
      _b('done', 11 * 60, 60, locked: true),
      _b('B', 11 * 60 + 15, 30),
    ]);
    expect(r.containsKey('done'), isFalse);
    expect(r, {'B': 11 * 60 + 30});
  });

  test('nothing is pushed past the end of the day: the block stops at 24:00',
      () {
    // m 22:00-23:30; B 22:30-23:30 would need 23:30-00:30, so it is clamped
    // to 23:00-24:00 (overlapping m a little) instead of leaving the day.
    final r = _push(22 * 60, 90, [_b('B', 22 * 60 + 30, 60)]);
    expect(r, {'B': _dayEnd - 60});
  });

  test('a block already at the very end of the day cannot move and is left as is',
      () {
    final r = _push(23 * 60, 60, [_b('B', 23 * 60, 60)]);
    expect(r, isEmpty);
  });

  test('the moved block itself is never in the result', () {
    final r = _push(10 * 60, 60, [_b('m', 10 * 60, 60), _b('B', 10 * 60, 30)]);
    expect(r.containsKey('m'), isFalse);
  });
}
