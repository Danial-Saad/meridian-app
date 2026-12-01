import 'dart:developer' as developer;
import 'package:flutter/services.dart';

class InstalledApp {
  final String packageName;
  final String name;
  final Uint8List icon;

  InstalledApp({
    required this.packageName,
    required this.name,
    required this.icon,
  });
}

// BUG FIX (audit report #7): every call on this channel used to propagate
// raw platform exceptions straight to the caller. Most call sites (7 of
// them in focus_screen.dart alone — pause, reset, skip, complete, timer
// expiry, preset change) never wrapped the call, so any native-side
// failure (permission revoked mid-session, an OEM quirk, the accessibility
// service not yet bound) surfaced as an unhandled exception and could
// crash the Focus screen at the exact moment a session was ending.
//
// Fixed at this layer instead of patching each of the ~10 call sites
// separately, so every current and future caller is protected the same
// way without relying on each one remembering to wrap its own call.
//
// The three methods split into two different failure philosophies on
// purpose, because they don't fail the same way to the user:
//   - startSession/endSession/openSettings are fire-and-forget from the
//     UI's point of view (nothing renders differently based on their
//     result) — swallow platform failures, log them for diagnosis, and
//     let the app keep running. A focus timer that can't reach the
//     blocking service should still finish the session and log the
//     minutes; it just won't have blocked anything this time.
//   - isPermissionGranted/getInstalledApps feed screen state directly
//     (the permission gate, the app list). Silently returning a fallback
//     here would show "no permission" or "no apps" as if that were the
//     true state, when it might just be a channel hiccup. These rethrow
//     as PlatformException so the existing try/catch in
//     app_selection_screen.dart can show its real error/retry UI instead
//     of a false permanent state.
class AppBlockingService {
  static const MethodChannel _channel = MethodChannel('meridian/app_blocker');

  static void _logFailure(String method, Object error) {
    developer.log(
      'AppBlockingService.$method failed: $error',
      name: 'AppBlockingService',
      level: 900, // warning
    );
  }

  // فحص صلاحية إمكانية الوصول
  // Rethrows on failure — callers (app_selection_screen.dart) already
  // handle this via try/catch and show a real error state with Retry,
  // instead of silently reporting "not granted" for what might just be
  // a transient channel error.
  static Future<bool> isPermissionGranted() async {
    try {
      return await _channel.invokeMethod('checkPermission') ?? false;
    } on PlatformException catch (e) {
      _logFailure('isPermissionGranted', e);
      rethrow;
    }
  }

  // فتح إعدادات الجهاز لمنح الصلاحية
  // Fire-and-forget from the UI's perspective — the actual permission
  // recheck happens later via didChangeAppLifecycleState when the person
  // returns to the app, not from this call's result. Swallow failures
  // (e.g. an OEM that doesn't support the accessibility-settings intent)
  // rather than crash a single button tap.
  static Future<void> openSettings() async {
    try {
      await _channel.invokeMethod('openSettings');
    } on PlatformException catch (e) {
      _logFailure('openSettings', e);
    }
  }

  // جلب التطبيقات المثبتة وأيقوناتها الحقيقية
  // Rethrows on failure — same reasoning as isPermissionGranted: this
  // feeds the app list directly, and the caller's existing try/catch
  // already distinguishes "genuinely no apps" from "failed to load".
  static Future<List<InstalledApp>> getInstalledApps() async {
    try {
      final List<dynamic> result =
          await _channel.invokeMethod('getInstalledApps');
      return result.map((e) {
        final map = e as Map<dynamic, dynamic>;
        return InstalledApp(
          packageName: map['package'] as String,
          name: map['name'] as String,
          icon: map['icon'] as Uint8List, // الأيقونة الأصلية كـ Bytes
        );
      }).toList();
    } on PlatformException catch (e) {
      _logFailure('getInstalledApps', e);
      rethrow;
    }
  }

  // بدء جلسة الحظر
  // Fire-and-forget: called from focus_screen.dart right after the timer
  // itself has already started. If this fails, the countdown and stats
  // logging must still proceed unaffected — the session just won't have
  // app-blocking active for that run.
  static Future<void> startSession(
      List<String> packages, int durationMinutes) async {
    if (packages.isEmpty) return;
    final endTime = DateTime.now()
        .add(Duration(minutes: durationMinutes))
        .millisecondsSinceEpoch;
    try {
      await _channel.invokeMethod('syncSession', {
        'packages': packages,
        'endTime': endTime,
      });
    } on PlatformException catch (e) {
      _logFailure('startSession', e);
    }
  }

  // إنهاء جلسة الحظر
  // Fire-and-forget, and deliberately the most defensive method here:
  // called from 7 different places in focus_screen.dart (pause, reset,
  // skip, manual complete, timer expiry, preset change, plus whatever
  // calls it next), several of them mid-way through updating other state
  // in the same function. An unhandled exception here previously meant
  // "the person tapped Pause" could crash the whole Focus screen. Letting
  // this fail silently (already-ended sessions, a not-yet-bound service,
  // etc.) leaves the rest of that state update to complete normally.
  static Future<void> endSession() async {
    try {
      await _channel.invokeMethod('cancelSession');
    } on PlatformException catch (e) {
      _logFailure('endSession', e);
    }
  }
}
