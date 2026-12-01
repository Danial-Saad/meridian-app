import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/screens/onboarding_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('new onboarding is not skipped by the old welcome pages flag', () async {
    // Someone who already saw the OLD welcome pages (old key = true).
    SharedPreferences.setMockInitialValues({
      'meridian_has_seen_onboarding': true,
    });
    expect(await OnboardingScreen.hasBeenSeen(), isFalse);
  });

  test('markSeen makes hasBeenSeen true', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await OnboardingScreen.hasBeenSeen(), isFalse);
    await OnboardingScreen.markSeen();
    expect(await OnboardingScreen.hasBeenSeen(), isTrue);
  });
}
