import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey, SystemNavigator;
import 'package:provider/provider.dart';

import 'l10n/app_localizations.dart'; // استيراد ملفات الترجمة

import 'models/domain.dart';
import 'screens/analytics_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/focus_screen.dart';
import 'screens/habits_screen.dart';
import 'screens/planner_screen.dart';
import 'screens/resources_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/tasks_screen.dart';
import 'services/notification_service.dart';
import 'services/app_update_service.dart';
import 'services/pending_navigation.dart';
import 'theme/surfaces.dart';
import 'services/tour_prefs.dart';
import 'store/meridian_store.dart';
import 'theme/app_theme.dart';
import 'utils/format_utils.dart';
import 'services/window_service.dart';
import 'widgets/planner/end_of_day_review_modal.dart';
import 'widgets/shell/desktop_shell.dart';
import 'widgets/shared/app_tour.dart';
import 'widgets/shared/confirm_dialog.dart';
import 'widgets/shared/meridian_logo.dart';
import 'widgets/shared/mrd_toast.dart';
import 'widgets/shared/tab_scope.dart';
import 'widgets/tasks/task_modal.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int _index = 0;
  String? _focusTaskId;
  bool _focusSessionActive = false;
  // The guided tour is on screen: no other pop-up (an update notice) on top of it.
  bool _tourOpen = false;

  // What the guided tour points its arrows at: the five bottom tabs and the
  // three icons in the top bar (analytics, resources, settings).
  final List<GlobalKey> _tabKeys = List.generate(5, (_) => GlobalKey());
  final List<GlobalKey> _barKeys = List.generate(3, (_) => GlobalKey());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PendingNavigation.tabIndex.addListener(_onPendingNavigation);
    PendingNavigation.tourRequested.addListener(_onTourRequested);
    if (PendingNavigation.tourRequested.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _onTourRequested());
    }
    if (PendingNavigation.tabIndex.value != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _onPendingNavigation(),
      );
    }
    unawaited(_maybeStartTourOnFirstLaunch());
    unawaited(_checkForAppUpdate());
    // UI/UX FIX (design critique #2): the automatic, unexplained
    // notification-permission prompt that used to fire here 600ms after
    // first launch now only ever happens from an explicit, informed tap
    // on the last page of onboarding_screen.dart — see that file for the
    // reasoning. First-time launches go through onboarding before ever
    // reaching AppShell, so by the time this screen exists at all, that
    // choice (enable now / not now) has already been made deliberately.
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    PendingNavigation.tabIndex.removeListener(_onPendingNavigation);
    PendingNavigation.tourRequested.removeListener(_onTourRequested);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A long-lived process can cross midnight without a restart, so repeating
    // tasks are topped up every time the app comes back to the foreground —
    // and every screen is refreshed if the day changed, so e.g. a habit's
    // "today" square turns into a missed ✕ instead of staying open until the
    // next change.
    if (state == AppLifecycleState.resumed && mounted) {
      final store = context.read<MeridianStore>();
      store.refreshIfDayChanged();
      store.ensureRecurringInstances();
    }
  }

  void _onPendingNavigation() {
    final target = PendingNavigation.tabIndex.value;
    if (target == null) return;
    PendingNavigation.tabIndex.value = null;
    setState(() {
      _index = target;
      _focusSessionActive = false;
    });
  }

  /// Each time the app opens, asks Google Play whether a newer version has been
  /// published. If so the person is told (at most once a day for the same
  /// version) and can update right away; see [AppUpdateService]. Android only.
  Future<void> _checkForAppUpdate() async {
    // Let the app finish starting first.
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    final offer = await AppUpdateService.check();
    if (offer == null || !mounted) return;
    if (!await AppUpdateService.isTimeToPrompt(offer)) return;
    // Never on top of the guided tour; it was not "marked as told", so the
    // next launch offers it.
    if (!mounted || _tourOpen) return;
    await AppUpdateService.markPrompted(offer);
    if (!mounted) return;
    _showUpdateAvailableDialog(offer);
  }

  void _showUpdateAvailableDialog(AppUpdateOffer offer) {
    final l10n = AppLocalizations.of(context)!;
    final c = context.read<ThemeController>().colors;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.bgElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: c.softBorder),
        ),
        icon: Icon(Icons.system_update, size: 30, color: c.primaryText),
        title: Text(
          l10n.updateAvailableTitle,
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 18, fontWeight: FontWeight.w600, color: c.text),
        ),
        content: Text(
          l10n.updateAvailableBody,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, height: 1.45, color: c.textDim),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.updateLaterButton,
                style: TextStyle(color: c.textDim)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: c.primary,
              foregroundColor: c.primaryInk,
            ),
            onPressed: () {
              Navigator.of(ctx).pop();
              _startUpdate(offer);
            },
            child: Text(l10n.updateNowButton),
          ),
        ],
      ),
    );
  }

  Future<void> _startUpdate(AppUpdateOffer offer) async {
    if (offer.flexibleAllowed) {
      // Play asks the person to confirm, downloads in the background, and we
      // show the "restart" banner when it is ready.
      final downloaded = await AppUpdateService.downloadInBackground();
      if (downloaded) _showUpdateBanner();
    } else if (offer.immediateAllowed) {
      await AppUpdateService.installNow();
    } else {
      await AppUpdateService.openStorePage();
    }
  }

  void _showUpdateBanner() {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final c = context.read<ThemeController>().colors;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentMaterialBanner();
    // A banner (not a snack bar) stays until the person chooses, so nobody
    // misses it.
    messenger.showMaterialBanner(
      MaterialBanner(
        backgroundColor: c.primaryBg,
        leading: Icon(Icons.system_update, color: c.primaryText),
        content: Text(
          l10n.updateDownloadedMessage,
          style: TextStyle(color: c.text, fontSize: 14, height: 1.35),
        ),
        actions: [
          TextButton(
            onPressed: () => messenger.hideCurrentMaterialBanner(),
            child: Text(l10n.updateLaterButton,
                style: TextStyle(color: c.textDim)),
          ),
          TextButton(
            onPressed: () {
              messenger.hideCurrentMaterialBanner();
              AppUpdateService.install();
            },
            child: Text(l10n.updateRestartButton,
                style: TextStyle(
                    color: c.primaryText, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  /// The guided tour opens by itself the first time the app is used (and only
  /// then): it used to depend on tapping "Show me around" at the end of
  /// onboarding, so people who tapped "Get started" / "Skip", or whose
  /// onboarding was skipped, never saw it. Whatever starts a tour marks it as
  /// seen, so this does nothing once the tour has been shown.
  Future<void> _maybeStartTourOnFirstLaunch() async {
    if (await TourPrefs.hasBeenSeen()) return;
    // Let the shell finish its first layout (the arrows need the tab bar to
    // exist) and the screen transition we arrived through to settle.
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    // Something else (Settings, "Show me around", F1) may have started it
    // while we waited.
    if (await TourPrefs.hasBeenSeen()) return;
    if (!mounted) return;
    _startTour();
  }

  // Settings (App guide) and the last onboarding page both ask for the tour
  // through PendingNavigation. The short delay lets the Settings page finish
  // closing so the tour opens over the tabs, not over a page that is leaving.
  void _onTourRequested() {
    if (!PendingNavigation.tourRequested.value) return;
    PendingNavigation.tourRequested.value = false;
    Future<void>.delayed(const Duration(milliseconds: 450), () {
      if (mounted) _startTour();
    });
  }

  /// Walks through every place in the app: the five tabs, then the three
  /// top-bar icons. Each step lights up its target and brings its tab up
  /// behind the card; when the tour ends the app returns to Today.
  void _startTour() {
    unawaited(TourPrefs.markSeen());
    final l10n = AppLocalizations.of(context)!;
    // On a wide window Analytics, Resources and Settings are pages of their
    // own (see build), so the tour can bring each one up behind its card.
    final wide = MediaQuery.sizeOf(context).width >= kDesktopBreakpoint;
    final steps = <TourStep>[
      TourStep(
        icon: Icons.home_outlined,
        title: l10n.navToday,
        body: l10n.tourTodayBody,
        points: [l10n.tourTodayP1, l10n.tourTodayP2, l10n.tourTodayP3],
        targetKey: _tabKeys[0],
        tab: 0,
      ),
      TourStep(
        icon: Icons.calendar_month_outlined,
        title: l10n.navPlanner,
        body: l10n.tourPlannerBody,
        points: [l10n.tourPlannerP1, l10n.tourPlannerP2, l10n.tourPlannerP3],
        targetKey: _tabKeys[1],
        tab: 1,
      ),
      TourStep(
        icon: Icons.track_changes_outlined,
        title: l10n.navFocus,
        body: l10n.tourFocusBody,
        points: [l10n.tourFocusP1, l10n.tourFocusP2, l10n.tourFocusP3],
        targetKey: _tabKeys[2],
        tab: 2,
      ),
      TourStep(
        icon: Icons.checklist_outlined,
        title: l10n.navTasks,
        body: l10n.tourTasksBody,
        points: [l10n.tourTasksP1, l10n.tourTasksP2, l10n.tourTasksP3],
        targetKey: _tabKeys[3],
        tab: 3,
      ),
      TourStep(
        icon: Icons.local_fire_department_outlined,
        title: l10n.navHabits,
        body: l10n.tourHabitsBody,
        points: [l10n.tourHabitsP1, l10n.tourHabitsP2, l10n.tourHabitsP3],
        targetKey: _tabKeys[4],
        tab: 4,
      ),
      TourStep(
        icon: Icons.bar_chart_outlined,
        title: l10n.analyticsTitle,
        body: l10n.tourAnalyticsBody,
        points: [
          l10n.tourAnalyticsP1,
          l10n.tourAnalyticsP2,
          l10n.tourAnalyticsP3,
        ],
        targetKey: _barKeys[0],
        tab: wide ? 5 : 0,
      ),
      TourStep(
        icon: Icons.library_books_outlined,
        title: l10n.resourcesTitle,
        body: l10n.tourResourcesBody,
        points: [
          l10n.tourResourcesP1,
          l10n.tourResourcesP2,
          l10n.tourResourcesP3,
        ],
        targetKey: _barKeys[1],
        tab: wide ? 6 : 0,
      ),
      TourStep(
        icon: Icons.settings_outlined,
        title: l10n.settings,
        body: l10n.tourSettingsBody,
        points: [
          l10n.tourSettingsP1,
          l10n.tourSettingsP2,
          l10n.tourSettingsP3,
        ],
        targetKey: _barKeys[2],
        tab: wide ? 7 : 0,
      ),
    ];
    _tourOpen = true;
    showAppTour(
      context,
      steps: steps,
      onStep: (step) {
        final tab = step.tab;
        if (tab != null && tab != _index) _goTo(tab);
      },
    ).then((_) {
      _tourOpen = false;
      if (mounted && _index != 0) _goTo(0);
    });
  }

  void _goTo(int index) => setState(() => _index = index);

  void _leaveFullScreen() => WindowService.setFullScreen(false);

  /// Keyboard shortcuts for the desktop layout: Ctrl+1..8 jump to a page,
  /// Ctrl+N starts a new task, F1 opens the guided tour, F11 toggles full
  /// screen and Esc leaves it.
  Map<ShortcutActivator, VoidCallback> _desktopShortcuts(bool fullScreen) {
    const digits = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
      LogicalKeyboardKey.digit7,
      LogicalKeyboardKey.digit8,
    ];
    return {
      const SingleActivator(LogicalKeyboardKey.keyN, control: true):
          _openNewTaskModal,
      const SingleActivator(LogicalKeyboardKey.f1): _startTour,
      if (WindowService.isDesktop)
        const SingleActivator(LogicalKeyboardKey.f11):
            WindowService.toggleFullScreen,
      if (fullScreen)
        const SingleActivator(LogicalKeyboardKey.escape):
            _leaveFullScreen,
      for (var i = 0; i < digits.length; i++)
        SingleActivator(digits[i], control: true): () => _goTo(i),
    };
  }

  /// The eight places the sidebar lists: the five everyday tabs, then
  /// Analytics, Resources and Settings. Every page fills the window; a page
  /// that reads better narrow can be capped with `maxContentWidth`.
  List<DesktopDestination> _desktopDestinations(AppLocalizations l10n) {
    return [
      DesktopDestination(
        icon: Icons.home_outlined,
        selectedIcon: Icons.home,
        label: l10n.navToday,
        itemKey: _tabKeys[0],
      ),
      DesktopDestination(
        icon: Icons.calendar_month_outlined,
        selectedIcon: Icons.calendar_month,
        label: l10n.navPlanner,
        itemKey: _tabKeys[1],
      ),
      DesktopDestination(
        icon: Icons.track_changes_outlined,
        selectedIcon: Icons.track_changes,
        label: l10n.navFocus,
        itemKey: _tabKeys[2],
      ),
      DesktopDestination(
        icon: Icons.checklist_outlined,
        selectedIcon: Icons.checklist,
        label: l10n.navTasks,
        itemKey: _tabKeys[3],
      ),
      DesktopDestination(
        icon: Icons.local_fire_department_outlined,
        selectedIcon: Icons.local_fire_department,
        label: l10n.navHabits,
        itemKey: _tabKeys[4],
      ),
      DesktopDestination(
        icon: Icons.bar_chart_outlined,
        selectedIcon: Icons.bar_chart,
        label: l10n.analyticsTitle,
        itemKey: _barKeys[0],
      ),
      DesktopDestination(
        icon: Icons.library_books_outlined,
        selectedIcon: Icons.library_books,
        label: l10n.resourcesTitle,
        itemKey: _barKeys[1],
      ),
      DesktopDestination(
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings,
        label: l10n.settings,
        itemKey: _barKeys[2],
      ),
    ];
  }

  void _setFocusSessionActive(bool active) {
    if (active == _focusSessionActive) return;
    setState(() => _focusSessionActive = active);
  }

  void _openNewTaskModal({int? presetStart, String? presetDate}) {
    final store = context.read<MeridianStore>();
    showTaskModal(
      context,
      mode: 'create',
      presetStart: presetStart,
      presetDate: presetDate ?? dayKey(DateTime.now()),
      timeFormat24: store.settings.timeFormat24,
      onSave: store.addTask,
    );
  }

  void _openEndOfDayReview() {
    final store = context.read<MeridianStore>();
    final stats = store.stats;
    final habits = store.habits;
    final todayKey = dayKey(DateTime.now());
    final habitsCompletedToday = habits
        .where((h) => h.logs[todayKey] == true)
        .length;
    showEndOfDayReviewModal(
      context,
      stats: stats,
      habitsCompleted: habitsCompletedToday,
      habitsTotal: habits.length,
      onSave: (wentWell, improve) {
        store.saveReview(
          todayKey,
          DailyReview(
            tasksCompleted: stats.completed,
            tasksTotal: stats.actionable,
            focusMinutes: stats.focusMinutes,
            habitsCompleted: habitsCompletedToday,
            habitsTotal: habits.length,
            wentWell: wentWell,
            improve: improve,
            savedAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
      },
    );
  }

  void _openFullScreen(
    Widget child,
    String Function(AppLocalizations) titleBuilder,
  ) {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (ctx) =>
                _FullScreenPage(titleBuilder: titleBuilder, child: child),
          ),
        )
        .then((_) {
          if (mounted && _index != 0) setState(() => _index = 0);
        });
  }

  void _handleBackPress() {
    if (_index != 0) {
      setState(() {
        _index = 0;
        _focusSessionActive = false;
      });
      return;
    }
    _confirmExit();
  }

  void _confirmExit() {
    final l10n = AppLocalizations.of(context)!;
    showMrdConfirm(
      context,
      title: l10n.exitMeridianTitle,
      description: l10n.exitMeridianDesc,
      confirmLabel: l10n.exitLabel,
      isDestructive: false,
      icon: Icons.exit_to_app,
      confirmIcon: Icons.exit_to_app,
      onConfirm: () => SystemNavigator.pop(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final l10n = AppLocalizations.of(context)!; // جلب نصوص الترجمة
    context.read<MeridianStore>().setLocalizations(l10n);
    NotificationService.setLocalizations(l10n);

    final wide = MediaQuery.sizeOf(context).width >= kDesktopBreakpoint;
    // The phone layout has five pages; the desktop one adds Analytics,
    // Resources and Settings as pages of their own. If the window shrinks
    // while one of those is open, fall back to Today.
    final shown = wide ? _index : (_index > 4 ? 0 : _index);

    final screens = <Widget>[
      DashboardScreen(
        onGoPlanner: () => _goTo(1),
        onGoFocus: (id) => setState(() {
          _focusTaskId = id;
          _index = 2;
        }),
        onNew: () => _openNewTaskModal(),
        onOpenReview: _openEndOfDayReview,
        onGoHabits: () => _goTo(4),
        onGoAnalytics: () {
          if (wide) {
            _goTo(5);
          } else {
            _openFullScreen(
              const AnalyticsScreen(),
              (l10n) => l10n.analyticsTitle,
            );
          }
        },
      ),
      PlannerScreen(
        onSlotClick: (start, date) =>
            _openNewTaskModal(presetStart: start, presetDate: date),
      ),
      FocusScreen(
        focusTaskId: _focusTaskId,
        setFocusTaskId: (id) => setState(() => _focusTaskId = id),
        isActive: shown == 2,
        onSessionActiveChanged: _setFocusSessionActive,
      ),
      const TasksScreen(),
      const HabitsScreen(),
      if (wide) ...[
        const AnalyticsScreen(),
        const ResourcesScreen(),
        const SettingsScreen(),
      ],
    ];

    if (wide) {
      return PopScope<Object?>(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          _handleBackPress();
        },
        child: Scaffold(
          backgroundColor: c.bg,
          body: ValueListenableBuilder<bool>(
            valueListenable: WindowService.fullScreen,
            builder: (context, fullScreen, _) => CallbackShortcuts(
              bindings: _desktopShortcuts(fullScreen),
              child: Focus(
                autofocus: true,
                child: DesktopShell(
                  destinations: _desktopDestinations(l10n),
                  index: shown,
                  onSelect: _goTo,
                  onNewTask: _openNewTaskModal,
                  onTour: _startTour,
                  onToggleFullScreen: WindowService.isDesktop
                      ? WindowService.toggleFullScreen
                      : null,
                  isFullScreen: fullScreen,
                  body: Stack(
                    children: [
                      IndexedStack(
                        index: shown,
                        children: [
                          for (var i = 0; i < screens.length; i++)
                            TickerMode(
                              enabled: i == shown,
                              child: TabScope(
                                active: i == shown,
                                child: screens[i],
                              ),
                            ),
                        ],
                      ),
                      const _ToastLayer(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBackPress();
      },
      child: Scaffold(
        backgroundColor: c.bg,
        appBar: AppBar(
          backgroundColor: c.bg,
          elevation: 0,
          scrolledUnderElevation: 0,
          titleSpacing: 16,
          title: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.asset(
              meridianLogoAsset(context),
              width: 30,
              height: 30,
              // BUG FIX (reported: logo in the app bar looks blurry/
              // pixelated/"ugly"). The source PNG is 1254x1254 — cacheWidth/
              // cacheHeight of 60 forced Flutter to downsample it in one
              // huge jump straight to 60px, which aliases hard on an icon
              // with thin linework (the wolf's ear, the compass ring).
              // Raised to 180 (6x the 30-logical-px display size) so the
              // decode target comfortably covers high-DPI screens (most
              // phones render at 2x-3x device pixel ratio, so a 30px
              // logical size is already 60-90 *physical* px before
              // considering the source image's own detail level) while
              // still being ~19x smaller than decoding at full source
              // resolution.
              cacheWidth: 180,
              cacheHeight: 180,
              filterQuality: FilterQuality.high,
            ),
          ),
          actions: _focusSessionActive
              ? const []
              : [
                  IconButton(
                    key: _barKeys[0],
                    icon: Icon(Icons.bar_chart_outlined, color: c.textDim),
                    tooltip: l10n.analyticsTitle,
                    onPressed: () => _openFullScreen(
                      const AnalyticsScreen(),
                      (l10n) => l10n.analyticsTitle,
                    ),
                  ),
                  IconButton(
                    key: _barKeys[1],
                    // Was a graduation cap (school_outlined), which is also the
                    // icon of the "Study" task category and read as "courses
                    // only". A stack of library books says "saved material".
                    icon: Icon(Icons.library_books_outlined, color: c.textDim),
                    tooltip: l10n.resourcesTitle,
                    onPressed: () => _openFullScreen(
                      const ResourcesScreen(),
                      (l10n) => l10n.resourcesTitle,
                    ),
                  ),
                  IconButton(
                    key: _barKeys[2],
                    icon: Icon(Icons.settings_outlined, color: c.textDim),
                    tooltip: l10n.settings, // النص المترجم للإعدادات
                    onPressed: () => _openFullScreen(
                      const SettingsScreen(),
                      (l10n) => l10n.settings,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
        ),
        body: Stack(
          children: [
            IndexedStack(
              index: shown,
              children: [
                for (var i = 0; i < screens.length; i++)
                  TickerMode(
                    enabled: i == shown,
                    child: TabScope(active: i == shown, child: screens[i]),
                  ),
              ],
            ),
            const _ToastLayer(),
          ],
        ),
        bottomNavigationBar: _focusSessionActive
            ? null
            : NavigationBarTheme(
                data: NavigationBarThemeData(
                  backgroundColor: c.bgElevated,
                  // No Material 3 tint or shadow: a hairline (below) separates
                  // the bar from the page instead.
                  elevation: 0,
                  surfaceTintColor: Colors.transparent,
                  indicatorColor: c.primaryBg,
                  labelTextStyle: WidgetStateProperty.resolveWith((states) {
                    final selected = states.contains(WidgetState.selected);
                    return TextStyle(
                      fontSize: 11,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected ? c.primaryText : c.textFaint,
                    );
                  }),
                  iconTheme: WidgetStateProperty.resolveWith((states) {
                    final selected = states.contains(WidgetState.selected);
                    return IconThemeData(
                      color: selected ? c.primaryText : c.textFaint,
                      size: 22,
                    );
                  }),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: c.softBorder)),
                  ),
                  child: NavigationBar(
                  selectedIndex: shown,
                  onDestinationSelected: _goTo,
                  height: 66,
                  destinations: [
                    NavigationDestination(
                      key: _tabKeys[0],
                      icon: const Icon(Icons.home_outlined),
                      selectedIcon: const Icon(Icons.home),
                      label: l10n.navToday,
                    ), // النص المترجم
                    NavigationDestination(
                      key: _tabKeys[1],
                      icon: const Icon(Icons.calendar_month_outlined),
                      selectedIcon: const Icon(Icons.calendar_month),
                      label: l10n.navPlanner,
                    ), // النص المترجم
                    NavigationDestination(
                      key: _tabKeys[2],
                      icon: const Icon(Icons.track_changes_outlined),
                      selectedIcon: const Icon(Icons.track_changes),
                      label: l10n.navFocus,
                    ), // النص المترجم
                    NavigationDestination(
                      key: _tabKeys[3],
                      icon: const Icon(Icons.checklist_outlined),
                      selectedIcon: const Icon(Icons.checklist),
                      label: l10n.navTasks,
                    ), // النص المترجم
                    NavigationDestination(
                      key: _tabKeys[4],
                      icon: const Icon(Icons.local_fire_department_outlined),
                      selectedIcon: const Icon(Icons.local_fire_department),
                      label: l10n.navHabits,
                    ), // النص المترجم
                  ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _FullScreenPage extends StatelessWidget {
  final Widget child;
  // BUG FIX: this used to be a plain `String title` resolved once, at
  // the moment the user tapped the icon that opened this page
  // (`l10n.settings` etc., evaluated at the *caller's* build time). A
  // StatelessWidget with a fixed String field never rebuilds that field
  // on its own, so if the in-app language was changed *while this page
  // was already open* (Settings is the obvious case — you're looking
  // right at the language picker), the page body re-rendered correctly
  // (it reads `AppLocalizations.of(context)` live, every build) but this
  // AppBar's title stayed frozen in whatever language was active at
  // push-time — e.g. a Russian "Настройки" title above an English
  // Settings body. Taking a builder instead and calling it with a fresh
  // `AppLocalizations.of(context)!` inside this widget's own `build()`
  // makes the title just as reactive as the body already was.
  final String Function(AppLocalizations) titleBuilder;
  const _FullScreenPage({required this.child, required this.titleBuilder});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        elevation: 0,
        foregroundColor: c.text,
        title: Text(
          titleBuilder(l10n),
          style: TextStyle(
            color: c.text,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: child,
    );
  }
}

class _ToastLayer extends StatelessWidget {
  const _ToastLayer();

  @override
  Widget build(BuildContext context) {
    // Listens to the toast only (see MeridianStore.toastListenable), so
    // showing/hiding a toast no longer rebuilds every screen.
    final c = context.watch<ThemeController>().colors;
    return ValueListenableBuilder(
      valueListenable: context.read<MeridianStore>().toastListenable,
      builder: (context, toast, _) {
        if (toast == null) return const SizedBox.shrink();
        return Positioned.fill(
          child: IgnorePointer(
            child: MrdToast(toast: toast, c: c),
          ),
        );
      },
    );
  }
}
