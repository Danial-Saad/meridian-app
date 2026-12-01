import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/utils/block_nudge.dart';

BlockTimes _nudge(int start, int duration,
        {int startDelta = 0, int durationDelta = 0}) =>
    nudgeBlock(
      start: start,
      duration: duration,
      startDelta: startDelta,
      durationDelta: durationDelta,
      dayStart: 0,
      dayEnd: 24 * 60,
      minDuration: 15,
    );

void main() {
  test('moves a block later and earlier by one step', () {
    expect(_nudge(600, 60, startDelta: 15), const BlockTimes(615, 60));
    expect(_nudge(600, 60, startDelta: -15), const BlockTimes(585, 60));
  });

  test('cannot move before the start of the day', () {
    expect(_nudge(10, 60, startDelta: -15), const BlockTimes(0, 60));
  });

  test('cannot move past the end of the day', () {
    // 23:00-24:00: moving later would leave the day.
    expect(_nudge(23 * 60, 60, startDelta: 15), const BlockTimes(23 * 60, 60));
    // A 10-minute block near the end is pulled back inside the day.
    expect(_nudge(23 * 60 + 50, 10, startDelta: 15),
        const BlockTimes(24 * 60 - 10, 10));
  });

  test('makes a block longer and shorter, keeping its start', () {
    expect(_nudge(600, 60, durationDelta: 15), const BlockTimes(600, 75));
    expect(_nudge(600, 60, durationDelta: -15), const BlockTimes(600, 45));
  });

  test('never gets shorter than the minimum', () {
    expect(_nudge(600, 15, durationDelta: -15), const BlockTimes(600, 15));
    expect(_nudge(600, 20, durationDelta: -15), const BlockTimes(600, 15));
  });

  test('cannot grow past the end of the day', () {
    expect(_nudge(23 * 60 + 30, 30, durationDelta: 15),
        const BlockTimes(23 * 60 + 30, 30));
  });

  test('no change requested means no change', () {
    expect(_nudge(600, 60), const BlockTimes(600, 60));
  });
}
