import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/utils/format_utils.dart';

void main() {
  group('FormatUtils Tests', () {
    test('pad2 formats numbers with leading zeros', () {
      expect(pad2(0), equals('00'));
      expect(pad2(7), equals('07'));
      expect(pad2(12), equals('12'));
      expect(pad2(99), equals('99'));
    });

    test('dayKey generates YYYY-MM-DD from DateTime', () {
      final date = DateTime(2026, 9, 29);
      expect(dayKey(date), equals('2026-09-29'));

      final singleDigits = DateTime(2026, 1, 5);
      expect(dayKey(singleDigits), equals('2026-01-05'));
    });

    test('uid generates 8-character unique alphanumeric strings', () {
      final id1 = uid();
      final id2 = uid();
      expect(id1.length, equals(8));
      expect(id2.length, equals(8));
      expect(id1, isNot(equals(id2)));
      expect(RegExp(r'^[a-z0-9]{8}$').hasMatch(id1), isTrue);
      expect(RegExp(r'^[a-z0-9]{8}$').hasMatch(id2), isTrue);
    });

    test('clampInt clamps values correctly', () {
      expect(clampInt(5, 0, 10), equals(5));
      expect(clampInt(-2, 0, 10), equals(0));
      expect(clampInt(15, 0, 10), equals(10));
    });

    test('clampDouble clamps values correctly', () {
      expect(clampDouble(0.5, 0.0, 1.0), equals(0.5));
      expect(clampDouble(-0.2, 0.0, 1.0), equals(0.0));
      expect(clampDouble(1.2, 0.0, 1.0), equals(1.0));
    });

    test('snapInt snaps double to nearest step integer', () {
      expect(snapInt(7.0, 15), equals(0));
      expect(snapInt(8.0, 15), equals(15));
      expect(snapInt(22.0, 15), equals(15));
      expect(snapInt(23.0, 15), equals(30));
    });

    test('fmtDurationShort formats minutes to hours and minutes', () {
      expect(fmtDurationShort(90), equals('1h 30m'));
      expect(fmtDurationShort(45), equals('0h 45m'));
      expect(fmtDurationShort(120), equals('2h 0m'));
      expect(fmtDurationShort(0), equals('0h 0m'));
    });

    test('parseDayKey correctly parses YYYY-MM-DD into DateTime', () {
      final dt = parseDayKey('2026-09-29');
      expect(dt.year, equals(2026));
      expect(dt.month, equals(9));
      expect(dt.day, equals(29));
    });
  });
}
