import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/services/tour_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TourPrefs.resetForTest();
  });

  test('a brand-new install has not seen the tour', () async {
    expect(await TourPrefs.hasBeenSeen(), isFalse);
  });

  test('once a tour has started it is remembered, also across restarts',
      () async {
    await TourPrefs.markSeen();
    expect(await TourPrefs.hasBeenSeen(), isTrue);

    // A new app process: nothing in memory, only what was saved.
    TourPrefs.resetForTest();
    expect(await TourPrefs.hasBeenSeen(), isTrue);
  });

  test('is true straight away, before the write has finished', () async {
    final pending = TourPrefs.markSeen(); // not awaited
    expect(await TourPrefs.hasBeenSeen(), isTrue);
    await pending;
  });

  test('a flag saved by an earlier run is honoured', () async {
    SharedPreferences.setMockInitialValues({'meridian_has_seen_tour': true});
    expect(await TourPrefs.hasBeenSeen(), isTrue);
  });
}
