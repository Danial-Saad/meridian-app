import 'package:flutter/foundation.dart';
import 'package:window_manager/window_manager.dart';

/// Window control for the desktop builds (Windows, macOS, Linux): full screen
/// with F11, Esc to leave it. Does nothing on phones and tablets.
///
/// Everything fails soft: if the window plugin is missing or refuses, the app
/// simply stays in its current window.
class WindowService {
  WindowService._();

  /// True while the window is full screen. The shell listens to this to swap
  /// the header button's icon.
  static final ValueNotifier<bool> fullScreen = ValueNotifier<bool>(false);

  static bool get isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux);

  /// Call once at startup, before the first frame.
  static Future<void> init() async {
    if (!isDesktop) return;
    try {
      await windowManager.ensureInitialized();
    } catch (e) {
      debugPrint('Window control unavailable: $e');
    }
  }

  /// Switches full screen on or off, going by the window's real state rather
  /// than our last guess (the user may also have changed it with the system).
  static Future<void> toggleFullScreen() async {
    if (!isDesktop) return;
    try {
      final current = await windowManager.isFullScreen();
      await setFullScreen(!current);
    } catch (e) {
      debugPrint('Could not toggle full screen: $e');
    }
  }

  static Future<void> setFullScreen(bool value) async {
    if (!isDesktop) return;
    try {
      await windowManager.setFullScreen(value);
      fullScreen.value = value;
    } catch (e) {
      debugPrint('Could not change full screen: $e');
    }
  }
}
