import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers whether the guided tour (the "App guide") has been shown.
///
/// The tour starts by itself the first time the app opens, once. Before this
/// it only started when the person tapped "Show me around" on the last
/// onboarding page, so anyone who tapped "Get started" or "Skip" (or whose
/// onboarding was skipped because a reinstall restored its flag from the
/// Android backup) never saw it unless they found it in Settings.
///
/// It is marked as seen the moment a tour *starts*, however it was started
/// (automatically, from Settings, F1...), so it never comes back by itself.
class TourPrefs {
  TourPrefs._();

  static const _key = 'meridian_has_seen_tour';

  // Set synchronously by [markSeen], so two code paths that both want to start
  // the tour in the same moment cannot both win while the write is in flight.
  static bool _seenThisRun = false;

  static Future<bool> hasBeenSeen() async {
    if (_seenThisRun) return true;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_key) ?? false;
    } catch (_) {
      // Cannot read the flag: err on the side of not interrupting anyone.
      return true;
    }
  }

  static Future<void> markSeen() async {
    _seenThisRun = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, true);
    } catch (_) {}
  }

  @visibleForTesting
  static void resetForTest() => _seenThisRun = false;
}
