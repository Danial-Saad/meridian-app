import 'package:flutter/material.dart';

import 'app_theme.dart';

/// The calmer "card" look of the Today screen.
///
/// Before, every card, row and button was boxed in the full-strength border
/// colour (slate-300 on light, slate-600 on dark), which reads as a grid of
/// outlines. Now a card is told apart from the page by a faint hairline plus,
/// on the light theme, a soft shadow (on the dark theme, which cannot show
/// shadows, by being a lighter step than the page). Less noise for the eye,
/// same structure.
extension MeridianSurfaces on MeridianColors {
  /// Hairline around a card: visible, but not a frame.
  Color get softBorder =>
      isDark ? const Color(0xFF2A364A) : const Color(0xFFE5EAF1);

  /// Soft lift under a card. Empty on the dark theme.
  List<BoxShadow> get softShadow => isDark
      ? const []
      : const [
          BoxShadow(
              color: Color(0x0F0F172A), blurRadius: 18, offset: Offset(0, 6)),
          BoxShadow(
              color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1)),
        ];

  /// A quiet background made from a brand / status colour (icon chips, "done"
  /// states). Stronger on dark, where a light tint would glow.
  Color tint(Color base, {double light = 0.12, double dark = 0.22}) =>
      base.withValues(alpha: isDark ? dark : light);
}
