import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/utils/geometry_utils.dart';

void main() {
  group('GeometryUtils Tests', () {
    test('polarToCartesian converts angles correctly', () {
      const cx = 100.0;
      const cy = 100.0;
      const r = 50.0;

      // 0 degrees corresponds to 12 o'clock (top): (cx, cy - r)
      final top = polarToCartesian(cx, cy, r, 0);
      expect(top.dx, closeTo(cx, 0.001));
      expect(top.dy, closeTo(cy - r, 0.001));

      // 90 degrees corresponds to 3 o'clock (right): (cx + r, cy)
      final right = polarToCartesian(cx, cy, r, 90);
      expect(right.dx, closeTo(cx + r, 0.001));
      expect(right.dy, closeTo(cy, 0.001));

      // 180 degrees corresponds to 6 o'clock (bottom): (cx, cy + r)
      final bottom = polarToCartesian(cx, cy, r, 180);
      expect(bottom.dx, closeTo(cx, 0.001));
      expect(bottom.dy, closeTo(cy + r, 0.001));
    });

    test('hourToAngle maps 24-hour day to 360 degrees', () {
      expect(hourToAngle(0), equals(0.0));
      expect(hourToAngle(6), equals(90.0));
      expect(hourToAngle(12), equals(180.0));
      expect(hourToAngle(18), equals(270.0));
      expect(hourToAngle(24), equals(360.0));
    });

    test('arcRadians calculates start and sweep angles correctly', () {
      final (startRad, sweepRad) = arcRadians(90, 180);
      expect(startRad, closeTo(0.0, 0.001));
      expect(sweepRad, closeTo(math.pi / 2, 0.001));
    });
  });
}
