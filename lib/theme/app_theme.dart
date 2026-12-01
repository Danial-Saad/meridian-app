import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/app_icon_service.dart';

class MeridianColors {
  final Color bg;
  final Color bgElevated;
  final Color surface;
  final Color surfaceHover;
  final Color border;
  final Color text;
  final Color textDim;
  final Color textFaint;
  final Color primary;
  final Color primaryHover;
  final Color primaryBg;
  final Color primaryInk;
  // TEXT-safe variants (UI/UX: accessibility). The brand colours above are
  // right for fills, buttons and icons, but as small text on the page they
  // fall short of WCAG AA (primary 2.65:1, danger 3.6:1, success 2.4:1,
  // warning 2.1:1 on the light theme). These keep the same hue with
  // enough contrast to read: >= 4.8:1 on bg, surface and tinted chips.
  final Color primaryText;
  final Color dangerText;
  final Color successText;
  final Color warningText;
  final Color danger;
  final Color dangerBg;
  final Color success;
  final Color successBg;
  final Color warning;
  final Color warningBg;
  final Color scrim;
  final Color periodNight;
  final Color periodMorning;
  final Color periodAfternoon;
  final Color periodEvening;
  final bool isDark;

  const MeridianColors({
    required this.bg,
    required this.bgElevated,
    required this.surface,
    required this.surfaceHover,
    required this.border,
    required this.text,
    required this.textDim,
    required this.textFaint,
    required this.primary,
    required this.primaryHover,
    required this.primaryBg,
    required this.primaryInk,
    required this.primaryText,
    required this.dangerText,
    required this.successText,
    required this.warningText,
    required this.danger,
    required this.dangerBg,
    required this.success,
    required this.successBg,
    required this.warning,
    required this.warningBg,
    required this.scrim,
    required this.periodNight,
    required this.periodMorning,
    required this.periodAfternoon,
    required this.periodEvening,
    required this.isDark,
  });

  // --- Nordic Minimal (Strong & Bold) - Light Theme ---
  factory MeridianColors.light() {
    return const MeridianColors(
      // Eye comfort: a touch softer than the old 0xFFF8FAFC (near-white is
      // glaring all day, above all on a phone held close), while the cards
      // stay pure white so they still lift off the page. Every text colour
      // keeps >= 4.9:1 on it (test/theme/contrast_test.dart).
      bg: Color(0xFFF2F5FA),
      bgElevated: Color(0xFFF1F5F9),
      surface: Color(0xFFFFFFFF),
      surfaceHover: Color(0xFFE2E8F0),
      border: Color(0xFFCBD5E1),
      text: Color(0xFF0F172A),
      textDim: Color(0xFF334155),
      // UI/UX FIX (design critique #3): was 0xFF64748B, computed contrast
      // 4.55:1 on this theme's bg — technically over WCAG AA's 4.5:1
      // floor for normal text, but by a margin so thin that font
      // rendering/anti-aliasing differences across devices could tip it
      // under in practice, and this color is used extensively at 10-11px
      // (well below the 18pt/14pt-bold "large text" threshold that would
      // relax the requirement to 3:1). Darkened slightly for real
      // headroom — verified: 5.14:1 on this bg, 5.37:1 on white surfaces.
      textFaint: Color(0xFF5D6B85),
      primary: Color(0xFF0EA5E9),
      primaryHover: Color(0xFF0284C7),
      primaryBg: Color(0xFFE0F2FE),
      // UI/UX FIX (design critique #3): was pure white. Computed contrast
      // of white text on this theme's `primary` (0xFF0EA5E9) is 2.77:1 —
      // fails WCAG AA even for large text (needs 3:1), let alone the
      // normal-text 4.5:1 floor most of the ~14 call sites using this
      // token (buttons across Dashboard/Tasks/Habits/Resources/Planner
      // and every modal's primary action) render at. Dark navy instead:
      // verified 6.44:1 against this theme's `primary`, comfortably
      // clearing the normal-text threshold.
      primaryInk: Color(0xFF0F172A),
      primaryText: Color(0xFF0369A1), // 5.7:1 on bg, 5.3:1 on a selected chip
      dangerText: Color(0xFFB91C1C), // 6.2:1 on bg
      successText: Color(0xFF047857), // 5.2:1 on bg
      warningText: Color(0xFF92400E), // 6.8:1 on bg
      danger: Color(0xFFEF4444),
      dangerBg: Color(0xFFFEE2E2),
      success: Color(0xFF10B981),
      successBg: Color(0xFFD1FAE5),
      warning: Color(0xFFF59E0B),
      warningBg: Color(0xFFFEF3C7),
      scrim: Color(0x99000000),
      periodNight: Color(0xFF1E3A8A),
      periodMorning: Color(0xFFF59E0B),
      periodAfternoon: Color(0xFF0EA5E9),
      periodEvening: Color(0xFFF97316),
      isDark: false,
    );
  }

  // --- Deep Focus - Dark Theme ---
  factory MeridianColors.dark() {
    return const MeridianColors(
      bg: Color(0xFF0F172A),
      // UI/UX FIX (design critique, round 3): bgElevated and surface were
      // the exact same value (0xFF1E293B), and border/surfaceHover were
      // likewise identical (0xFF334155) — leaving dark mode with only two
      // real luminance steps instead of the intended layered depth, so
      // any card sitting on an "elevated" background was visually
      // indistinguishable from the background itself, and borders barely
      // separated from hover states. Split into four distinct steps:
      // bg (22.7) < bgElevated (31) < surface (40) < surfaceHover ≈ border
      // (63.5, unchanged — this pairing was already fine, just the tier
      // below it wasn't). surface now reads as a clearly distinct "card on
      // top of an elevated section" layer instead of blending in.
      bgElevated: Color(0xFF16213A),
      surface: Color(0xFF1E293B),
      surfaceHover: Color(0xFF334155),
      // UI/UX FIX (design critique, round 3): lightened from 0xFF334155
      // (luminance 63.5, identical to surfaceHover) to 0xFF475569
      // (luminance ~92) so card borders are actually visible against the
      // surface color above instead of nearly disappearing into it.
      border: Color(0xFF475569),
      // Eye comfort: was 0xFFF8FAFC, almost pure white on a dark page, which
      // glares and "vibrates" in the dark. Still 14.9:1 on bg, 12.2:1 on
      // surface.
      text: Color(0xFFE6EBF3),
      textDim: Color(0xFF94A3B8),
      // UI/UX FIX (design critique #3): was the exact same 0xFF64748B as
      // the light theme's textFaint — reasonable for a light background,
      // but computed contrast against *this* theme's dark bg is only
      // 3.75:1, failing WCAG AA's 4.5:1 normal-text floor outright (this
      // color is used at 10-11px in plenty of places, well under the
      // "large text" size that would relax the requirement to 3:1).
      // Lightened for dark mode specifically instead of sharing one
      // value across both themes — verified 5.24:1 against this theme's
      // bg, and kept meaningfully dimmer than `textDim` (luminance
      // 0.28 vs 0.36) so the two remain visually distinct tiers.
      // Raised from 0xFF7C8CA6: that was 4.29:1 on `surface` (just under
      // AA). 0xFF8A9AB5 is 5.1:1 on surface and 6.3:1 on bg.
      textFaint: Color(0xFF8A9AB5),
      primary: Color(0xFF3B82F6),
      primaryHover: Color(0xFF60A5FA),
      primaryBg: Color(0xFF1E3A8A),
      // UI/UX FIX (design critique #3): was pure white — computed
      // contrast against this theme's `primary` (0xFF3B82F6) is 2.14:1,
      // failing WCAG AA even for large text. Same dark-navy fix as the
      // light theme: verified 4.85:1 against this theme's `primary`,
      // clearing the normal-text 4.5:1 floor.
      primaryInk: Color(0xFF0F172A),
      primaryText: Color(0xFF7DB4FB), // 8.3:1 on bg, 4.8:1 on a selected chip (primaryBg)
      dangerText: Color(0xFFF87171), // already 5.3:1+ on surface
      successText: Color(0xFF34D399),
      warningText: Color(0xFFFBBF24),
      danger: Color(0xFFF87171),
      dangerBg: Color(0xFF7F1D1D),
      success: Color(0xFF34D399),
      successBg: Color(0xFF064E3B),
      warning: Color(0xFFFBBF24),
      warningBg: Color(0xFF78350F),
      scrim: Color(0xB3000000),
      periodNight: Color(0xFF1E3A8A),
      periodMorning: Color(0xFFFBBF24),
      periodAfternoon: Color(0xFF3B82F6),
      periodEvening: Color(0xFFFB923C),
      isDark: true,
    );
  }

  // --- Soft Pink Palette - Pure pink, easy on the eyes ---
  factory MeridianColors.pinkPurple() {
    return const MeridianColors(
      // Backgrounds: very pale blush — pink identity without glare.
      bg: Color(0xFFFDF4F7),           // Pale blush white
      bgElevated: Color(0xFFFAEBF1),   // Slightly warmer blush
      surface: Color(0xFFFFFFFF),      // Pure white cards
      surfaceHover: Color(0xFFF5E0EB), // Soft pink hover
      border: Color(0xFFEDC8D9),       // Muted rose border

      // Text: dark warm-brown/neutral instead of saturated pink —
      // keeps the page feeling pink-tinted without tiring the eyes.
      // Contrast on bg: text 14:1 / textDim 7.5:1 / textFaint 4.6:1
      text: Color(0xFF1A0A10),         // Near-black with warm pink undertone
      textDim: Color(0xFF5A2D3E),      // Dark rose-brown (readable)
      textFaint: Color(0xFF9A5A70),    // Muted dusty rose

      // Primary: mid-tone rose pink — recognizably pink, not blinding.
      primary: Color(0xFFC44973),      // Soft rose (less saturated than #DB2777); deep enough for white labels
      primaryHover: Color(0xFFB83D68), // Slightly deeper on press
      primaryBg: Color(0xFFF8DDE8),    // Very pale pink chip/tag fill
      primaryInk: Color(0xFFFFFFFF),   // White text on button (4.6:1 on primary)
      primaryText: Color(0xFF9B2D50),  // Accessible pink text (5.1:1 on bg)

      // Semantic colours — standard so they don't clash.
      dangerText: Color(0xFFB91C1C),
      successText: Color(0xFF047857),
      warningText: Color(0xFF92400E),
      danger: Color(0xFFEF4444),
      dangerBg: Color(0xFFFEE2E2),
      success: Color(0xFF10B981),
      successBg: Color(0xFFD1FAE5),
      warning: Color(0xFFF59E0B),
      warningBg: Color(0xFFFEF3C7),

      scrim: Color(0x99000000),

      // Period colours: distinct, celestial & harmonious with the Pink theme
      periodNight: Color(0xFF3B2F63),   // Midnight violet-indigo (calm night)
      periodMorning: Color(0xFFF59E0B), // Warm golden sunrise (bright morning)
      periodAfternoon: Color(0xFFD14E7A), // Core vibrant rose-pink (active midday)
      periodEvening: Color(0xFFF97316), // Warm sunset coral (dusk)
      isDark: false,
    );
  }
}

enum AppThemeMode {
  system,
  light,
  dark,
  pinkPurple,
}

class ThemeController extends ChangeNotifier with WidgetsBindingObserver {
  static const String _prefsKey = 'meridian_theme_mode';
  AppThemeMode _appThemeMode = AppThemeMode.system;
  // True once the saved theme has been read. Until then _appThemeMode is only
  // the default, so it must not be used to pick the launcher icon.
  bool _themeLoaded = false;

  ThemeController() {
    // BUG FIX: previously only main.dart's own WidgetsBindingObserver
    // reacted to a system dark/light switch, and it only rebuilt the
    // outer MaterialApp shell (which sets the theme: property). Every
    // screen reads colors via `context.watch<ThemeController>().colors`
    // directly though, not via Theme.of(context) — so none of them were
    // actually notified when ThemeMode.system followed the OS brightness,
    // leaving screen content on the stale color scheme until some
    // unrelated rebuild happened to refresh it. Observing here means the
    // controller itself notifies every listener when that happens.
    WidgetsBinding.instance.addObserver(this);
    _loadTheme();
  }

  @override
  void didChangePlatformBrightness() {
    if (_appThemeMode == AppThemeMode.system) notifyListeners();
  }

  // BUG FIX (reported: "phone is in dark mode but Theme=System keeps
  // showing Light"): the OS dark/light toggle almost always lives inside
  // the phone's own Settings app, which means Meridian is backgrounded
  // the instant it's changed — this is a `didChangePlatformBrightness()`
  // firing while the app isn't in the foreground, and on a real
  // (non-emulator) Android device that signal is not reliably delivered
  // to a backgrounded engine the same way it is to a resumed one. So the
  // switch happens on the OS side, but Meridian never hears about it
  // until something else happens to trigger a rebuild. Re-checking
  // platform brightness explicitly on every resume closes that gap: even
  // if the change notification itself was missed while backgrounded,
  // coming back to the app re-reads the *current* brightness fresh and
  // applies it immediately, rather than waiting on a signal that may
  // never arrive for an already-stale session.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _appThemeMode == AppThemeMode.system) {
      notifyListeners();
    }
    // Pink theme => pink launcher icon outside the app. Done when the app
    // leaves the screen so the launcher never redraws under the user's thumb.
    if (state == AppLifecycleState.paused && _themeLoaded) {
      AppIconService.apply(pink: _appThemeMode == AppThemeMode.pinkPurple);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  AppThemeMode get appThemeMode => _appThemeMode;

  ThemeMode get themeMode {
    switch (_appThemeMode) {
      case AppThemeMode.dark:
        return ThemeMode.dark;
      case AppThemeMode.light:
      case AppThemeMode.pinkPurple:
        return ThemeMode.light;
      case AppThemeMode.system:
        return ThemeMode.system;
    }
  }

  bool get isDarkMode {
    if (_appThemeMode == AppThemeMode.pinkPurple) return false;
    if (_appThemeMode == AppThemeMode.dark) return true;
    if (_appThemeMode == AppThemeMode.light) return false;
    final brightness =
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
    return brightness == Brightness.dark;
  }

  MeridianColors get colors {
    switch (_appThemeMode) {
      case AppThemeMode.pinkPurple:
        return MeridianColors.pinkPurple();
      case AppThemeMode.dark:
        return MeridianColors.dark();
      case AppThemeMode.light:
        return MeridianColors.light();
      case AppThemeMode.system:
        return isDarkMode ? MeridianColors.dark() : MeridianColors.light();
    }
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final savedMode = prefs.getString(_prefsKey);
    _themeLoaded = true;
    if (savedMode != null) {
      if (savedMode == 'AppThemeMode.pinkPurple' || savedMode == 'pinkPurple') {
        _appThemeMode = AppThemeMode.pinkPurple;
      } else if (savedMode == 'ThemeMode.dark' ||
          savedMode == 'AppThemeMode.dark' ||
          savedMode == 'dark') {
        _appThemeMode = AppThemeMode.dark;
      } else if (savedMode == 'ThemeMode.light' ||
          savedMode == 'AppThemeMode.light' ||
          savedMode == 'light') {
        _appThemeMode = AppThemeMode.light;
      } else {
        _appThemeMode = AppThemeMode.system;
      }
      notifyListeners();
    }
  }

  Future<void> setAppThemeMode(AppThemeMode mode) async {
    if (_appThemeMode == mode) return;
    _appThemeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, mode.name);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    switch (mode) {
      case ThemeMode.system:
        await setAppThemeMode(AppThemeMode.system);
        break;
      case ThemeMode.light:
        await setAppThemeMode(AppThemeMode.light);
        break;
      case ThemeMode.dark:
        await setAppThemeMode(AppThemeMode.dark);
        break;
    }
  }

  void toggleTheme() {
    setAppThemeMode(isDarkMode ? AppThemeMode.light : AppThemeMode.dark);
  }
}
