import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_shell.dart';
import '../constants.dart';
import '../l10n/app_localizations.dart';
import '../models/domain.dart';
import '../services/notification_service.dart';
import '../store/meridian_store.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import '../widgets/shared/buttons.dart';
import '../widgets/shared/themed_svg.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  // v2 = the redesigned onboarding (Plan -> Habits -> Notifications ->
  // Alex vs Luna). The old welcome pages stored 'meridian_has_seen_onboarding';
  // reusing that key made the new onboarding skip itself for everyone who had
  // already opened the app once (including the Android-backup-restored flag).
  static const _prefsKey = 'meridian_has_seen_onboarding_v2';

  static Future<bool> hasBeenSeen() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prefsKey) ?? false;
  }

  static Future<void> markSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, true);
  }

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  final _nameCtrl = TextEditingController();
  int _page = 0;
  static const _pageCount = 4;

  // Order: Plan (with name) -> Habits (with goals) -> Notifications -> Welcome & Companion (Alex vs Luna).
  static const _notifPage = 2;

  // Starter habits offered in step 2. Names are localized (see _habitLabel);
  // the emoji and colour are language-independent.
  static const _habitEmojis = ['📚', '💧', '🏃', '🧘'];
  static const _habitColorIdx = [5, 0, 2, 3]; // into kHabitColors

  // Selected starter habits in step 2 (indexes into _habitEmojis).
  final Set<int> _selectedHabits = {};

  @override
  void initState() {
    super.initState();
    try {
      final store = context.read<MeridianStore>();
      // Someone who already has habits (an update, not a first install) gets
      // nothing pre-selected, so "Get started" never adds habits they didn't
      // ask for. A new person starts with the first two ticked.
      if (store.rawData.habits.isEmpty) _selectedHabits.addAll({0, 1});
      final existing = store.settings.userName;
      if (existing != null && existing.isNotEmpty) _nameCtrl.text = existing;
    } catch (_) {
      // No store in scope (widget tests): behave like a first install.
      _selectedHabits.addAll({0, 1});
    }
  }

  String _habitLabel(AppLocalizations l10n, int i) {
    switch (i) {
      case 0:
        return l10n.onboardingHabitReading;
      case 1:
        return l10n.onboardingHabitWater;
      case 2:
        return l10n.onboardingHabitMove;
      default:
        return l10n.onboardingHabitMindful;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  void _goToPage(int page) {
    _controller.animateToPage(
      page,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _finish({bool addHabits = true}) async {
    final name = _nameCtrl.text.trim();
    final l10n = AppLocalizations.of(context)!;
    try {
      final store = context.read<MeridianStore>();
      if (name.isNotEmpty) {
        store.updateSettings((s) => s.copyWith(userName: name));
      }
      // Create the starter habits the person ticked in step 2. Skips any
      // whose name already exists, so nobody ends up with duplicates.
      final existingNames =
          store.rawData.habits.map((h) => h.name.trim().toLowerCase()).toSet();
      final today = dayKey(DateTime.now());
      // "Skip" skips: it never adds habits the person didn't confirm.
      for (final i in (addHabits ? (_selectedHabits.toList()..sort()) : <int>[])) {
        final habitName = _habitLabel(l10n, i);
        if (existingNames.contains(habitName.trim().toLowerCase())) continue;
        store.addHabit(
          NewHabit(
            name: habitName,
            emoji: _habitEmojis[i],
            color: colorToHex(kHabitColors[_habitColorIdx[i]]),
            createdDate: today,
          ),
          silent: true,
        );
      }
    } catch (_) {}
    await OnboardingScreen.markSeen();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const AppShell()),
    );
  }

  Future<void> _enableNotifications() async {
    final granted =
        await NotificationService.requestInitialPermissionIfNeeded();
    if (granted && mounted) {
      try {
        final store = context.read<MeridianStore>();
        store.updateSettings((s) => s.copyWith(
              notificationsEnabled: true,
              taskRemindersEnabled: true,
              habitRemindersEnabled: true,
              dailyPlanningRemindersEnabled: true,
            ));
      } catch (_) {}
      await NotificationService.requestExactAlarmPermissionIfNeeded();
    }
    if (mounted) _goToPage(_pageCount - 1);
  }

  @override
  Widget build(BuildContext context) {
    final themeController = context.watch<ThemeController>();
    final c = themeController.colors;
    final l10n = AppLocalizations.of(context)!;
    final isLastPage = _page == _pageCount - 1;
    final isNotifPage = _page == _notifPage;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            // Top Bar with Skip Button
            SizedBox(
              height: 48,
              child: Align(
                alignment: AlignmentDirectional.topEnd,
                child: (isLastPage || isNotifPage)
                    ? null
                    : Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: MrdButton(
                          type: MrdButtonType.text,
                          onPressed: () => _finish(addHabits: false),
                          label: l10n.skipButtonLabel,
                        ),
                      ),
              ),
            ),

            // Page View
            Expanded(
              child: PageView(
                controller: _controller,
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  // Page 1: Plan & Name
                  _OnboardingPage(
                    c: c,
                    icon: Icons.center_focus_strong_outlined,
                    illustration: 'assets/illustrations/onboarding_plan.svg',
                    title: l10n.onboardingPlanTitle,
                    subtitle: l10n.onboardingPlanSubtitle,
                    extraContent: Container(
                      margin: const EdgeInsets.only(top: 22),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: c.border),
                      ),
                      child: TextField(
                        controller: _nameCtrl,
                        style: TextStyle(color: c.text, fontSize: 14),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          icon: Icon(Icons.person_outline,
                              color: c.primary, size: 20),
                          hintText: l10n.yourNameHint,
                          hintStyle:
                              TextStyle(color: c.textFaint, fontSize: 13),
                        ),
                      ),
                    ),
                  ),

                  // Page 2: Habits & Routine
                  _OnboardingPage(
                    c: c,
                    icon: Icons.local_fire_department_outlined,
                    illustration: 'assets/illustrations/onboarding_habits.svg',
                    title: l10n.onboardingHabitsTitle,
                    subtitle: l10n.onboardingHabitsSubtitle,
                    extraContent: Container(
                      margin: const EdgeInsets.only(top: 18),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          for (var i = 0; i < _habitEmojis.length; i++)
                            _buildHabitChip(
                                i,
                                '${_habitEmojis[i]} ${_habitLabel(l10n, i)}',
                                c),
                        ],
                      ),
                    ),
                  ),

                  // Page 3: Notifications
                  _OnboardingPage(
                    c: c,
                    icon: Icons.notifications_active_outlined,
                    illustration:
                        'assets/illustrations/onboarding_notifications.svg',
                    title: l10n.onboardingNotifTitle,
                    subtitle: l10n.onboardingNotifSubtitle,
                  ),

                  // Page 4: Welcome & Theme Selection (Alex vs Luna)
                  _WelcomeThemePage(
                    c: c,
                    l10n: l10n,
                    themeController: themeController,
                  ),
                ],
              ),
            ),

            // Pagination Dots
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_pageCount, (i) {
                  final active = i == _page;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: active ? 22 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: active ? c.primary : c.border,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  );
                }),
              ),
            ),

            // Bottom Buttons
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: isNotifPage
                  ? Row(
                      children: [
                        Expanded(
                          child: MrdButton(
                            type: MrdButtonType.outlined,
                            onPressed: () => _goToPage(_page + 1),
                            label: l10n.notNowButton,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: MrdButton(
                            type: MrdButtonType.primary,
                            onPressed: _enableNotifications,
                            label: l10n.enableNotificationsButton,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: MrdButton(
                            type: MrdButtonType.primary,
                            onPressed: isLastPage
                                ? _finish
                                : () => _goToPage(_page + 1),
                            label: isLastPage
                                ? l10n.onboardingGetStartedButton
                                : l10n.onboardingNextButton,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHabitChip(int index, String label, MeridianColors c) {
    final isSelected = _selectedHabits.contains(index);
    return InkWell(
      onTap: () {
        setState(() {
          if (isSelected) {
            _selectedHabits.remove(index);
          } else {
            _selectedHabits.add(index);
          }
        });
      },
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? c.primaryBg : c.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? c.primary : c.border,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
            color: isSelected ? c.primaryText : c.textDim,
          ),
        ),
      ),
    );
  }
}

class _OnboardingPage extends StatelessWidget {
  final MeridianColors c;
  final IconData icon;
  final String title;
  final String subtitle;
  final String? illustration;
  final Widget? extraContent;

  const _OnboardingPage({
    required this.c,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.illustration,
    this.extraContent,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final artHeight = (box.maxHeight * 0.36).clamp(110.0, 260.0);
      return SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (illustration != null)
                    ThemedSvg(asset: illustration!, height: artHeight)
                  else
                    Container(
                      width: 110,
                      height: 110,
                      decoration: BoxDecoration(
                        color: c.primaryBg,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 50, color: c.primary),
                    ),
                  const SizedBox(height: 28),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: c.text,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: c.textDim,
                      fontSize: 14,
                      height: 1.45,
                    ),
                  ),
                  if (extraContent != null) extraContent!,
                ],
              ),
            ),
          ),
        ),
      );
    });
  }
}

class _WelcomeThemePage extends StatelessWidget {
  final MeridianColors c;
  final AppLocalizations l10n;
  final ThemeController themeController;

  const _WelcomeThemePage({
    required this.c,
    required this.l10n,
    required this.themeController,
  });

  @override
  Widget build(BuildContext context) {
    final isPink = themeController.appThemeMode == AppThemeMode.pinkPurple;
    final dpr = MediaQuery.devicePixelRatioOf(context);

    return LayoutBuilder(builder: (context, box) {
      return SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Title
                  Text(
                    l10n.onboardingWelcomeTitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: c.text,
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'اختر رفيقك ومظهرك المفضل للبدء:',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: c.textDim,
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Character Cards
                  Row(
                    children: [
                      // Alex Card
                      Expanded(
                        child: _CharacterCard(
                          name: 'Alex',
                          subtitle: 'كلاسيكي وهادئ',
                          imageAsset: 'assets/illustrations/mascot_welcome.webp',
                          isSelected: !isPink,
                          accentColor: const Color(0xFF0EA5E9),
                          onTap: () {
                            themeController.setAppThemeMode(AppThemeMode.light);
                          },
                          dpr: dpr,
                          c: c,
                        ),
                      ),
                      const SizedBox(width: 14),

                      // Luna Card
                      Expanded(
                        child: _CharacterCard(
                          name: 'Luna',
                          subtitle: 'وردي ناعم ومبهج',
                          imageAsset: 'assets/illustrations/luna_cutout.webp',
                          isSelected: isPink,
                          accentColor: const Color(0xFFC44973),
                          onTap: () {
                            themeController
                                .setAppThemeMode(AppThemeMode.pinkPurple);
                          },
                          dpr: dpr,
                          c: c,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }
}

class _CharacterCard extends StatelessWidget {
  final String name;
  final String subtitle;
  final String imageAsset;
  final bool isSelected;
  final Color accentColor;
  final VoidCallback onTap;
  final double dpr;
  final MeridianColors c;

  const _CharacterCard({
    required this.name,
    required this.subtitle,
    required this.imageAsset,
    required this.isSelected,
    required this.accentColor,
    required this.onTap,
    required this.dpr,
    required this.c,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.fromLTRB(10, 14, 10, 14),
        decoration: BoxDecoration(
          color: isSelected
              ? accentColor.withValues(alpha: 0.08)
              : c.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: isSelected ? accentColor : c.border,
            width: isSelected ? 2.2 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: accentColor.withValues(alpha: 0.18),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Column(
          children: [
            // Character Image on soft glow
            SizedBox(
              height: 160,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 130,
                    height: 130,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          accentColor.withValues(
                              alpha: isSelected ? 0.22 : 0.08),
                          accentColor.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                  Image.asset(
                    imageAsset,
                    height: 155,
                    fit: BoxFit.contain,
                    cacheHeight: (155 * dpr).round(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Name & Indicator
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isSelected ? accentColor : c.text,
                  ),
                ),
                if (isSelected) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.check_circle, size: 16, color: accentColor),
                ],
              ],
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                color: isSelected ? accentColor : c.textDim,
                fontWeight: isSelected ? FontWeight.w500 : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
