import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/l10n/app_localizations.dart';
import 'package:meridian/screens/onboarding_screen.dart';
import 'package:meridian/theme/app_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppLocalizations> _open(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(
    ChangeNotifierProvider<ThemeController>.value(
      value: ThemeController(),
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: OnboardingScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return AppLocalizations.of(tester.element(find.byType(OnboardingScreen)))!;
}

void main() {
  testWidgets(
      'onboarding order: Plan, Habits, notifications question, then Welcome last',
      (tester) async {
    final l10n = await _open(tester);

    // Page 1: Plan, with Skip available.
    expect(find.text(l10n.onboardingPlanTitle), findsOneWidget);
    expect(find.text(l10n.skipButtonLabel), findsOneWidget);

    // Page 2: Habits.
    await tester.tap(find.text(l10n.onboardingNextButton));
    await tester.pumpAndSettle();
    expect(find.text(l10n.onboardingHabitsTitle), findsOneWidget);

    // Page 3: the notification question with its two choices and no Skip.
    await tester.tap(find.text(l10n.onboardingNextButton));
    await tester.pumpAndSettle();
    expect(find.text(l10n.onboardingNotifTitle), findsOneWidget);
    expect(find.text(l10n.enableNotificationsButton), findsOneWidget);
    expect(find.text(l10n.notNowButton), findsOneWidget);
    expect(find.text(l10n.skipButtonLabel), findsNothing);
    expect(find.text(l10n.onboardingWelcomeTitle), findsNothing);

    // "Not now" moves ON to the closing Welcome page; it does not finish.
    await tester.tap(find.text(l10n.notNowButton));
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsOneWidget);

    // Page 4 (last): Welcome to Meridian, a single "Get started", no Skip.
    expect(find.text(l10n.onboardingWelcomeTitle), findsOneWidget);
    expect(find.text(l10n.onboardingGetStartedButton), findsOneWidget);
    expect(find.text(l10n.onboardingNextButton), findsNothing);
    expect(find.text(l10n.skipButtonLabel), findsNothing);
    expect(find.text(l10n.enableNotificationsButton), findsNothing);
  });

  testWidgets('the closing page shows the Meridian mascot', (tester) async {
    final l10n = await _open(tester);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text(l10n.onboardingNextButton));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text(l10n.notNowButton));
    await tester.pumpAndSettle();

    final mascot = find.byWidgetPredicate((w) =>
        w is Image &&
        w.image is ResizeImage &&
        (w.image as ResizeImage).imageProvider is AssetImage &&
        ((w.image as ResizeImage).imageProvider as AssetImage).assetName ==
            'assets/illustrations/mascot_welcome.webp');
    expect(mascot, findsOneWidget);
  });
}
