import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/services/window_service.dart';

/// Full screen is a desktop-only feature: on a phone nothing may happen, and
/// nothing may throw.
void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('desktop platforms get window control, phones do not', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(WindowService.isDesktop, isTrue);
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    expect(WindowService.isDesktop, isTrue);
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    expect(WindowService.isDesktop, isTrue);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(WindowService.isDesktop, isFalse);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(WindowService.isDesktop, isFalse);
  });

  test('on a phone, full screen requests do nothing', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await WindowService.init();
    await WindowService.setFullScreen(true);
    await WindowService.toggleFullScreen();
    expect(WindowService.fullScreen.value, isFalse);
  });
}
