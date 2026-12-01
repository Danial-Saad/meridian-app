import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../shared/meridian_logo.dart';

/// From this window width up (Windows, Chrome OS, tablets, a phone on its
/// side) the app swaps its bottom bar for a sidebar.
const double kDesktopBreakpoint = 900;

/// From this width up the sidebar shows labels; below it, icons only.
const double kSidebarExtendedBreakpoint = 1180;

/// One place the sidebar can take you.
class DesktopDestination {
  const DesktopDestination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.itemKey,
    this.maxContentWidth = double.infinity,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;

  /// Lets the guided tour point at this item.
  final GlobalKey itemKey;

  /// How wide this page may grow. Pages fill the window by default; give a
  /// number to keep one that reads better narrow from stretching.
  final double maxContentWidth;
}

/// The desktop layout: a sidebar with every destination, a page header with
/// the actions that matter most, and the page itself filling the rest of the
/// window.
///
/// The first [primaryCount] destinations are the everyday tabs; the rest are
/// tools, set apart by a divider.
class DesktopShell extends StatelessWidget {
  const DesktopShell({
    super.key,
    required this.destinations,
    required this.index,
    required this.onSelect,
    required this.body,
    required this.onNewTask,
    required this.onTour,
    this.onToggleFullScreen,
    this.isFullScreen = false,
  });

  static const int primaryCount = 5;

  final List<DesktopDestination> destinations;
  final int index;
  final ValueChanged<int> onSelect;
  final Widget body;
  final VoidCallback onNewTask;
  final VoidCallback onTour;

  /// When set, the header offers a full-screen button (desktop windows only).
  final VoidCallback? onToggleFullScreen;
  final bool isFullScreen;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final current = destinations[index];
    final subtitle = index == 0
        ? MaterialLocalizations.of(context).formatFullDate(DateTime.now())
        : null;

    return Row(
      children: [
        _Sidebar(
          destinations: destinations,
          index: index,
          onSelect: onSelect,
          onTour: onTour,
          extended: width >= kSidebarExtendedBreakpoint,
        ),
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: current.maxContentWidth),
              child: Column(
                children: [
                  _Header(
                    title: current.label,
                    subtitle: subtitle,
                    onNewTask: onNewTask,
                    onToggleFullScreen: onToggleFullScreen,
                    isFullScreen: isFullScreen,
                  ),
                  Expanded(child: body),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.onNewTask,
    this.subtitle,
    this.onToggleFullScreen,
    this.isFullScreen = false,
  });

  final String title;
  final String? subtitle;
  final VoidCallback onNewTask;
  final VoidCallback? onToggleFullScreen;
  final bool isFullScreen;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final l10n = AppLocalizations.of(context)!;
    final sub = subtitle;

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 22, 20, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: c.text,
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                  ),
                ),
                if (sub != null) ...[
                  const SizedBox(height: 4),
                  Text(sub, style: TextStyle(color: c.textDim, fontSize: 14)),
                ],
              ],
            ),
          ),
          if (onToggleFullScreen != null) ...[
            IconButton(
              onPressed: onToggleFullScreen,
              tooltip:
                  '${isFullScreen ? l10n.windowExitFullScreen : l10n.windowFullScreen} (F11)',
              icon: Icon(
                isFullScreen ? Icons.fullscreen_exit : Icons.fullscreen,
                color: c.textDim,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Tooltip(
            message: 'Ctrl+N',
            child: FilledButton.icon(
              onPressed: onNewTask,
              icon: const Icon(Icons.add, size: 20),
              label: Text(l10n.newTaskModalTitle),
              style: FilledButton.styleFrom(
                backgroundColor: c.primary,
                foregroundColor: c.primaryInk,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.destinations,
    required this.index,
    required this.onSelect,
    required this.onTour,
    required this.extended,
  });

  final List<DesktopDestination> destinations;
  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onTour;
  final bool extended;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final l10n = AppLocalizations.of(context)!;

    return Container(
      width: extended ? 248 : 76,
      decoration: BoxDecoration(
        color: c.bgElevated,
        border: BorderDirectional(end: BorderSide(color: c.border)),
      ),
      child: Column(
        children: [
          _Brand(extended: extended),
          Expanded(
            child: ListView(
              padding: EdgeInsets.symmetric(
                horizontal: extended ? 12 : 10,
                vertical: 4,
              ),
              children: [
                for (var i = 0; i < destinations.length; i++) ...[
                  if (i == DesktopShell.primaryCount)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      child: Divider(height: 1, color: c.border),
                    ),
                  _SidebarItem(
                    destination: destinations[i],
                    shortcut: 'Ctrl+${i + 1}',
                    selected: i == index,
                    extended: extended,
                    onTap: () => onSelect(i),
                  ),
                  const SizedBox(height: 2),
                ],
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              extended ? 12 : 10,
              8,
              extended ? 12 : 10,
              14,
            ),
            child: extended
                ? _GuideCard(onTour: onTour)
                : IconButton(
                    onPressed: onTour,
                    tooltip: l10n.tourTitle,
                    icon: Icon(Icons.explore_outlined, color: c.textDim),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand({required this.extended});

  final bool extended;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;

    return Padding(
      padding: EdgeInsets.fromLTRB(extended ? 18 : 0, 22, extended ? 18 : 0, 14),
      child: Row(
        mainAxisAlignment:
            extended ? MainAxisAlignment.start : MainAxisAlignment.center,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Image.asset(
              meridianLogoAsset(context),
              width: 36,
              height: 36,
              cacheWidth: 216,
              cacheHeight: 216,
              filterQuality: FilterQuality.high,
            ),
          ),
          if (extended) ...[
            const SizedBox(width: 10),
            Text(
              'Meridian',
              style: TextStyle(
                color: c.text,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.destination,
    required this.shortcut,
    required this.selected,
    required this.extended,
    required this.onTap,
  });

  final DesktopDestination destination;
  final String shortcut;
  final bool selected;
  final bool extended;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final foreground = selected ? c.primaryText : c.textDim;
    final icon = Icon(
      selected ? destination.selectedIcon : destination.icon,
      size: 21,
      color: foreground,
    );

    return Tooltip(
      message: '${destination.label} ($shortcut)',
      waitDuration: const Duration(milliseconds: 500),
      child: Semantics(
        selected: selected,
        child: Material(
          key: destination.itemKey,
          color: selected ? c.primaryBg : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            hoverColor: c.primary.withValues(alpha: 0.08),
            child: SizedBox(
              height: 44,
              child: Stack(
                alignment: AlignmentDirectional.centerStart,
                children: [
                  // The marker that says "you are here".
                  if (selected)
                    PositionedDirectional(
                      start: 0,
                      top: 11,
                      bottom: 11,
                      width: 3,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: c.primary,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  if (extended)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 14),
                      child: Row(
                        children: [
                          icon,
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              destination.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: foreground,
                                fontSize: 14,
                                fontWeight:
                                    selected ? FontWeight.w600 : FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Center(child: icon),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Alex, with a way to replay the guided tour at any time.
class _GuideCard extends StatelessWidget {
  const _GuideCard({required this.onTour});

  final VoidCallback onTour;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final l10n = AppLocalizations.of(context)!;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.primaryBg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Image.asset(
                'assets/illustrations/mascot_welcome.webp',
                height: 92,
                cacheHeight: 276,
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.tourTitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: c.text,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onTour,
                style: FilledButton.styleFrom(
                  backgroundColor: c.primary,
                  foregroundColor: c.primaryInk,
                ),
                child: Text(l10n.tourStartButton),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
