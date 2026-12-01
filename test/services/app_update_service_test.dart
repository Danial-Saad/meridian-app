import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/services/app_update_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('off Android (tests, Windows)', () {
    test('there is never an offer', () async {
      expect(await AppUpdateService.check(), isNull);
    });

    test('installing with nothing downloaded never throws', () async {
      await AppUpdateService.install();
    });
  });

  group('when to tell the person about an update', () {
    final now = DateTime(2026, 11, 9, 12);
    int ms(DateTime d) => d.millisecondsSinceEpoch;

    test('the first time, always', () {
      expect(
        AppUpdateService.shouldPrompt(
            versionCode: 5, lastCode: null, lastAtMs: null, now: now),
        isTrue,
      );
    });

    test('not again within a day for the same version', () {
      expect(
        AppUpdateService.shouldPrompt(
            versionCode: 5,
            lastCode: 5,
            lastAtMs: ms(now.subtract(const Duration(hours: 3))),
            now: now),
        isFalse,
      );
    });

    test('again after a day for the same version', () {
      expect(
        AppUpdateService.shouldPrompt(
            versionCode: 5,
            lastCode: 5,
            lastAtMs: ms(now.subtract(const Duration(hours: 25))),
            now: now),
        isTrue,
      );
    });

    test('a newer version is announced straight away', () {
      expect(
        AppUpdateService.shouldPrompt(
            versionCode: 6,
            lastCode: 5,
            lastAtMs: ms(now.subtract(const Duration(minutes: 5))),
            now: now),
        isTrue,
      );
    });

    test('remembering a prompt is what stops the next one', () async {
      const offer = AppUpdateOffer(
          versionCode: 7, flexibleAllowed: true, immediateAllowed: false);
      expect(await AppUpdateService.isTimeToPrompt(offer), isTrue);
      await AppUpdateService.markPrompted(offer);
      expect(await AppUpdateService.isTimeToPrompt(offer), isFalse);
    });
  });
}
