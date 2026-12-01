import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/utils/block_push.dart';
import 'package:meridian/utils/schedule_conflicts.dart';

BlockSpan b(String id, int start, int duration, {bool locked = false}) =>
    BlockSpan(id: id, start: start, duration: duration, locked: locked);

int h(int hours, [int minutes = 0]) => hours * 60 + minutes;

void main() {
  group('minutesBetween ("from 5 to 7:15")', () {
    test('same day', () {
      expect(minutesBetween(h(17), h(19, 15)), 135);
      expect(minutesBetween(h(6, 30), h(8, 10)), 100);
    });
    test('an end before the start is the next day', () {
      expect(minutesBetween(h(23), h(1)), 120);
      expect(minutesBetween(h(22, 30), h(0)), 90);
    });
    test('the same time twice is not a task', () {
      expect(minutesBetween(h(9), h(9)), 0);
    });
  });

  group('spansOverlap', () {
    test('overlapping and touching', () {
      expect(spansOverlap(h(6, 30), 100, h(7, 30), 60), isTrue); // the screenshot
      expect(spansOverlap(h(9), 60, h(10), 60), isFalse); // back to back is fine
      expect(spansOverlap(h(9), 60, h(9, 30), 15), isTrue); // inside
      expect(spansOverlap(h(10), 60, h(9), 60), isFalse);
    });
  });

  group('blocksInTheWay', () {
    final plan = [b('a', h(6, 30), 100), b('c', h(20), 60), b('x', h(7), 30, locked: true)];

    test('finds the running block, earliest first', () {
      final hit = blocksInTheWay(start: h(7, 30), duration: 60, others: plan);
      expect(hit.map((e) => e.id), ['a']);
    });
    test('completed / skipped blocks never get in the way', () {
      expect(blocksInTheWay(start: h(7), duration: 15, others: [b('x', h(7), 30, locked: true)]), isEmpty);
    });
    test('the block being edited does not conflict with itself', () {
      expect(blocksInTheWay(start: h(6, 30), duration: 100, others: plan, ignoreId: 'a'), isEmpty);
    });
    test('free time between blocks is free', () {
      expect(blocksInTheWay(start: h(8, 10), duration: 60, others: plan), isEmpty);
    });
  });

  group('firstFreeStart', () {
    final plan = [b('a', h(6, 30), 100), b('c', h(8, 30), 60)]; // 6:30-8:10, 8:30-9:30

    test('right when the running task ends, if it fits before the next', () {
      expect(firstFreeStart(from: h(7, 30), duration: 20, others: plan), h(8, 10));
    });
    test('after the next one too when it does not fit in the gap', () {
      expect(firstFreeStart(from: h(7, 30), duration: 60, others: plan), h(9, 30));
    });
    test('the requested start when it is already free', () {
      expect(firstFreeStart(from: h(10), duration: 60, others: plan), h(10));
    });
    test('null when it cannot fit before the day ends', () {
      expect(firstFreeStart(from: h(23), duration: 90, others: [b('z', h(22), 90)]), isNull);
    });
    test('ignores history and the block being edited', () {
      expect(firstFreeStart(from: h(7), duration: 30, others: [b('a', h(6, 30), 100, locked: true)]), h(7));
      expect(firstFreeStart(from: h(7), duration: 30, others: plan, ignoreId: 'a'), h(7));
    });
  });

  group('startAfterRunningBlocks (dropping a block in the planner)', () {
    final others = [b('a', h(6, 30), 100)]; // 6:30-8:10

    test('a drop inside a running block starts when it ends', () {
      expect(
        startAfterRunningBlocks(movedId: 'm', start: h(7, 30), duration: 60, others: others, dayEnd: kMinutesPerDay),
        h(8, 10),
      );
    });
    test('a drop above it (it becomes a following block) is left alone', () {
      expect(
        startAfterRunningBlocks(movedId: 'm', start: h(6), duration: 60, others: others, dayEnd: kMinutesPerDay),
        h(6),
      );
    });
    test('leaving one lands inside the next: keeps going', () {
      final chain = [b('a', h(6), 90), b('c', h(7), 60)]; // 6:00-7:30, 7:00-8:00
      expect(
        startAfterRunningBlocks(movedId: 'm', start: h(6, 30), duration: 30, others: chain, dayEnd: kMinutesPerDay),
        h(8),
      );
    });
    test('no room left in the day: unchanged', () {
      expect(
        startAfterRunningBlocks(movedId: 'm', start: h(23), duration: 60, others: [b('a', h(22), 90)], dayEnd: kMinutesPerDay),
        h(23),
      );
    });
  });

  group('overlap detection and repair (the screenshot)', () {
    // 6:30-8:10 and 7:30-8:30 and an 8:30 task.
    final plan = [b('a', h(6, 30), 100), b('b', h(7, 30), 60), b('c', h(8, 30), 60)];

    test('detects overlaps, ignores history', () {
      expect(hasOverlaps(plan), isTrue);
      expect(hasOverlaps([b('a', h(9), 60), b('b', h(10), 60)]), isFalse);
      expect(hasOverlaps([b('a', h(9), 60), b('b', h(9, 30), 60, locked: true)]), isFalse);
    });

    test('slides later blocks after the earlier ones, like dominoes', () {
      expect(resolveOverlaps(plan, dayEnd: kMinutesPerDay), {'b': h(8, 10), 'c': h(9, 10)});
    });

    test('nothing moves when nothing overlaps', () {
      expect(resolveOverlaps([b('a', h(9), 60), b('b', h(10), 30)], dayEnd: kMinutesPerDay), isEmpty);
    });

    test('never moves a block earlier or past the end of the day', () {
      final late = [b('a', h(22), 120), b('b', h(23), 60)];
      expect(resolveOverlaps(late, dayEnd: kMinutesPerDay), isEmpty);
    });

    test('equal starts: one stays, the other follows', () {
      final same = [b('a', h(9), 60), b('b', h(9), 30)];
      expect(resolveOverlaps(same, dayEnd: kMinutesPerDay), {'b': h(10)});
    });
  });
}
