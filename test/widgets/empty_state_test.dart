import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/l10n/app_localizations.dart';
import 'package:meridian/theme/app_theme.dart';
import 'package:meridian/widgets/shared/empty_state.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _host(Widget child) {
  SharedPreferences.setMockInitialValues({});
  return ChangeNotifierProvider<ThemeController>.value(
    value: ThemeController(),
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

void main() {
  testWidgets('icon mode shows title, subtitle and runs the action',
      (tester) async {
    var tapped = false;
    await tester.pumpWidget(_host(EmptyState(
      title: 'Nothing here',
      subtitle: 'Add something',
      actionLabel: 'Add it',
      onAction: () => tapped = true,
    )));
    await tester.pumpAndSettle();

    expect(find.text('Nothing here'), findsOneWidget);
    expect(find.text('Add something'), findsOneWidget);
    expect(find.byIcon(Icons.auto_awesome), findsOneWidget);
    expect(find.byType(SvgPicture), findsNothing);

    await tester.tap(find.text('Add it'));
    expect(tapped, isTrue);
  });

  testWidgets('with an illustration it draws the SVG instead of the icon',
      (tester) async {
    await tester.pumpWidget(_host(const EmptyState(
      title: 'No tasks',
      subtitle: 'Create one',
      illustration: 'assets/illustrations/empty_tasks.svg',
    )));
    await tester.pumpAndSettle();

    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.byIcon(Icons.auto_awesome), findsNothing);
    expect(find.text('No tasks'), findsOneWidget);
  });

  testWidgets('a PNG/WebP illustration (the mascot) is drawn as an image',
      (tester) async {
    await tester.pumpWidget(_host(const EmptyState(
      title: 'No habits',
      subtitle: 'Add one',
      illustration: 'assets/illustrations/mascot_habits.webp',
      illustrationHeight: 190,
    )));
    await tester.pumpAndSettle();

    expect(find.byType(SvgPicture), findsNothing);
    expect(find.byIcon(Icons.auto_awesome), findsNothing);
    expect(
        find.descendant(
            of: find.byType(EmptyState), matching: find.byType(Image)),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a missing illustration file leaves the text and button intact',
      (tester) async {
    var tapped = false;
    await tester.pumpWidget(_host(EmptyState(
      title: 'Still fine',
      subtitle: 'Text survives',
      actionLabel: 'Go',
      onAction: () => tapped = true,
      illustration: 'assets/illustrations/does_not_exist.svg',
    )));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(SvgPicture), findsNothing);
    expect(find.text('Still fine'), findsOneWidget);
    await tester.tap(find.text('Go'));
    expect(tapped, isTrue);
  });

  testWidgets('reduced motion: content is fully visible immediately',
      (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(_host(const EmptyState(
      title: 'Instant',
      subtitle: 'No fade',
    )));
    await tester.pump(); // a single frame, no settling

    final fade = tester.widget<FadeTransition>(find.descendant(
        of: find.byType(EmptyState), matching: find.byType(FadeTransition)));
    expect(fade.opacity.value, 1.0);
  });
}
