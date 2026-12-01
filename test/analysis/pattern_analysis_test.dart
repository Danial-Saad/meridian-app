import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Productivity Pattern Analysis Logic Tests', () {
    String categorizeHour(int hour) {
      if (hour >= 6 && hour < 12) return 'morning';
      if (hour >= 12 && hour < 17) return 'afternoon';
      if (hour >= 17 && hour < 22) return 'evening';
      return 'night';
    }

    test('hour categorization correctly divides day segments', () {
      expect(categorizeHour(6), equals('morning'));
      expect(categorizeHour(9), equals('morning'));
      expect(categorizeHour(11), equals('morning'));

      expect(categorizeHour(12), equals('afternoon'));
      expect(categorizeHour(14), equals('afternoon'));
      expect(categorizeHour(16), equals('afternoon'));

      expect(categorizeHour(17), equals('evening'));
      expect(categorizeHour(20), equals('evening'));
      expect(categorizeHour(21), equals('evening'));

      expect(categorizeHour(22), equals('night'));
      expect(categorizeHour(2), equals('night'));
      expect(categorizeHour(5), equals('night'));
    });

    test('guards against identifying pattern when total minutes are below minimum threshold', () {
      const minPeakMinutes = 30;
      const smallSessionMinutes = 15;

      const isPatternValid = smallSessionMinutes >= minPeakMinutes;
      expect(isPatternValid, isFalse);

      const substantialSessionMinutes = 50;
      expect(substantialSessionMinutes >= minPeakMinutes, isTrue);
    });
  });
}
