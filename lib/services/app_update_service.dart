import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// A newer version of the app that Google Play has for this device.
class AppUpdateOffer {
  const AppUpdateOffer({
    required this.versionCode,
    required this.flexibleAllowed,
    required this.immediateAllowed,
  });

  /// Play's `versionCode` of the new build (0 when Play did not say).
  final int versionCode;

  /// Can be downloaded in the background while the app keeps running.
  final bool flexibleAllowed;

  /// Can be installed through Play's full-screen update screen.
  final bool immediateAllowed;
}

/// "A new version is available" for people still on an old version (Android,
/// through Google Play).
///
/// Each time the app opens it asks Play whether a newer version has been
/// published for this device. If so the app tells the person and, when they
/// agree, Play downloads it in the background (a "flexible" update) and the app
/// shows a "downloaded, restart" banner.
///
/// Everything is best effort and silent on failure: nothing happens off
/// Android (Windows, tests), when the app was not installed from Google Play
/// (a debug build, `adb install`, a file sent by chat), or when there is no
/// newer version. Play only reports an update after it has finished rolling the
/// release out to that device, which can take some hours after publishing.
class AppUpdateService {
  AppUpdateService._();

  static const _packageName = 'com.danialsaad.meridian';
  static const _promptCodeKey = 'meridian_update_prompt_code';
  static const _promptAtKey = 'meridian_update_prompt_at';

  /// How long to leave someone alone after they were told about an update, if
  /// it is still the same version. A newer version is announced straight away.
  static const Duration remindEvery = Duration(hours: 24);

  static bool _checked = false;

  /// The update Play offers, or null (none, not from Play, off Android...).
  /// Asks Play once per app run, unless [force] is true.
  static Future<AppUpdateOffer?> check({bool force = false}) async {
    if (_checked && !force) return null;
    if (kIsWeb || !Platform.isAndroid) return null;
    _checked = true;
    try {
      final info = await InAppUpdate.checkForUpdate();
      if (info.updateAvailability != UpdateAvailability.updateAvailable) {
        return null;
      }
      return AppUpdateOffer(
        versionCode: info.availableVersionCode ?? 0,
        flexibleAllowed: info.flexibleUpdateAllowed,
        immediateAllowed: info.immediateUpdateAllowed,
      );
    } catch (e) {
      debugPrint('App update check skipped: $e');
      return null;
    }
  }

  /// Whether to tell the person about [versionCode] now: always for a version
  /// they were not told about yet, otherwise at most once per [every].
  @visibleForTesting
  static bool shouldPrompt({
    required int versionCode,
    required int? lastCode,
    required int? lastAtMs,
    required DateTime now,
    Duration every = remindEvery,
  }) {
    if (lastCode == null || lastAtMs == null || lastCode != versionCode) {
      return true;
    }
    final last = DateTime.fromMillisecondsSinceEpoch(lastAtMs);
    return now.difference(last) >= every;
  }

  /// True when it is time to show the "update available" message for [offer].
  static Future<bool> isTimeToPrompt(AppUpdateOffer offer) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return shouldPrompt(
        versionCode: offer.versionCode,
        lastCode: prefs.getInt(_promptCodeKey),
        lastAtMs: prefs.getInt(_promptAtKey),
        now: DateTime.now(),
      );
    } catch (_) {
      return true;
    }
  }

  /// Remember that the person has just been told about [offer].
  static Future<void> markPrompted(AppUpdateOffer offer) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_promptCodeKey, offer.versionCode);
      await prefs.setInt(_promptAtKey, DateTime.now().millisecondsSinceEpoch);
    } catch (_) {}
  }

  /// Downloads the update in the background. Completes with true once it is
  /// downloaded and ready to [install]; false when the person declined Play's
  /// own confirmation or the download failed.
  static Future<bool> downloadInBackground() async {
    try {
      final result = await InAppUpdate.startFlexibleUpdate();
      return result == AppUpdateResult.success;
    } catch (e) {
      debugPrint('App update download failed: $e');
      return false;
    }
  }

  /// Installs the downloaded version; Play restarts the app into it.
  static Future<void> install() async {
    try {
      await InAppUpdate.completeFlexibleUpdate();
    } catch (e) {
      debugPrint('App update install failed: $e');
    }
  }

  /// Play's full-screen update (used when a background download is not allowed).
  static Future<void> installNow() async {
    try {
      await InAppUpdate.performImmediateUpdate();
    } catch (e) {
      debugPrint('Immediate app update failed: $e');
    }
  }

  /// Last resort when Play will not update in-app: the app's Play Store page.
  static Future<void> openStorePage() async {
    try {
      await launchUrl(
        Uri.parse('https://play.google.com/store/apps/details?id=$_packageName'),
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      debugPrint('Could not open the store page: $e');
    }
  }
}
