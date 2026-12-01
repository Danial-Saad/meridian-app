import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import '../../store/meridian_store.dart';

/// Tells a bottom-navigation tab whether it is the one on screen.
///
/// AppShell keeps all five tabs alive in an IndexedStack so each keeps its
/// scroll position and state. The cost was that every store change rebuilt
/// all five, although only one is visible. A tab that reads the store with
/// [watchActiveStore] skips those rebuilds while hidden and refreshes itself
/// the moment it is shown again.
class TabScope extends InheritedWidget {
  const TabScope({super.key, required this.active, required super.child});

  final bool active;

  /// `true` when there is no [TabScope] above (e.g. a screen opened full
  /// screen), so such screens behave exactly as before.
  static bool isActive(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TabScope>()?.active ?? true;

  @override
  bool updateShouldNotify(TabScope oldWidget) => oldWidget.active != active;
}

/// Drop-in replacement for `context.watch<MeridianStore>()` for tab screens.
///
/// While the tab is visible it rebuilds on every store change, as before.
/// While hidden it ignores them; on becoming visible [TabScope] rebuilds it,
/// and that rebuild reads the latest data, so nothing is ever stale on screen.
MeridianStore watchActiveStore(BuildContext context) {
  final active = TabScope.isActive(context);
  context.select<MeridianStore, int>((s) => active ? s.revision : -1);
  return context.read<MeridianStore>();
}
