import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../theme/app_theme.dart';

const _kLogoAsset = 'assets/icon/app_icon.png';
const _kPinkLogoAsset = 'assets/icon/app_icon_pink.png';

/// The in-app logo: the pink cat-clock logo while the Pink theme is active,
/// the normal Meridian logo otherwise. Reads the theme without throwing when
/// there is no ThemeController above (e.g. the off-screen share card).
String meridianLogoAsset(BuildContext context) {
  final theme = context.watch<ThemeController?>();
  return theme?.appThemeMode == AppThemeMode.pinkPurple
      ? _kPinkLogoAsset
      : _kLogoAsset;
}
