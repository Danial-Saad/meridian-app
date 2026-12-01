import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Swaps the *launcher* icon (home screen / app drawer) between the normal
/// Meridian logo and the pink cat-clock logo used with the Pink theme.
///
/// Android only: the manifest has two activity-aliases (IconDefault /
/// IconPink) and MainActivity.kt enables exactly one of them. Everywhere else
/// this is a no-op.
///
/// It is applied when the app goes to the background (see ThemeController),
/// not the moment the theme is picked: changing the launcher entry while the
/// app is on screen can make some launchers restart or flicker the app.
class AppIconService {
  static const _channel = MethodChannel('com.danialsaad.meridian/app_icon');

  static bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> apply({required bool pink}) async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod<void>('setPinkIcon', {'pink': pink});
    } on PlatformException catch (e) {
      debugPrint('AppIconService: could not switch icon: ${e.message}');
    } on MissingPluginException {
      // Running without the Android host (tests, other embedders).
    }
  }
}
