import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/l10n/app_localizations.dart';
import 'package:meridian/theme/app_theme.dart';
import 'package:meridian/widgets/shared/app_tour.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _steps = [
  TourStep(
    icon: Icons.home_outlined,
    title: 'First stop',
    body: 'First body',
    points: ['one', 'two', 'three'],
    tab: 0,
  ),
  TourStep(
    icon: Icons.checklist_outlined,
    title: 'Second stop',
    body: 'Second body',
    points: ['four', 'five', 'six'],
    tab: 3,
  ),
];

Future<AppLocalizations> _open(
  WidgetTester tester, {
  required List<TourStep> steps,
  void Function(TourStep step)? onStep,
  Widget? bottomBar,
  Widget? leftTarget,
}) async {
  SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(
    ChangeNotifierProvider<ThemeController>.value(
      value: ThemeController(),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            bottomNavigationBar: bottomBar,
            body: Row(
              children: [
                if (leftTarget != null) leftTarget,
                Expanded(
                  child: Center(
                    child: TextButton(
                      onPressed: () =>
                          showAppTour(context, steps: steps, onStep: onStep),
                      child: const Text('open'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  final l10n = AppLocalizations.of(tester.element(find.text('open')))!;
  await tester.tap(find.text('open'));
  // The tour pulses forever, so it never "settles": pump fixed time instead.
  await tester.pump(const Duration(milliseconds: 400));
  return l10n;
}

void main() {
  testWidgets('the tour steps forward and back, reports each stop, and closes',
      (tester) async {
    final seen = <String>[];
    final l10n = await _open(
      tester,
      steps: _steps,
      onStep: (step) => seen.add(step.title),
    );

    // Stop 1: no Back, Skip available, counter 1 / 2.
    expect(find.text('First stop'), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
    expect(find.text(l10n.backButton), findsNothing);
    expect(find.text(l10n.skipButtonLabel), findsOneWidget);
    expect(seen, ['First stop']);

    // Stop 2 is the last: Back and Done, no Skip.
    await tester.tap(find.text(l10n.onboardingNextButton));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Second stop'), findsOneWidget);
    expect(find.text('2 / 2'), findsOneWidget);
    expect(find.text(l10n.backButton), findsOneWidget);
    expect(find.text(l10n.tourDoneButton), findsOneWidget);
    expect(find.text(l10n.skipButtonLabel), findsNothing);
    expect(seen, ['First stop', 'Second stop']);

    // Back returns to the first stop and reports it again.
    await tester.tap(find.text(l10n.backButton));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('First stop'), findsOneWidget);
    expect(seen, ['First stop', 'Second stop', 'First stop']);

    // Skip closes the tour from any stop. Closing is animated, so one frame
    // starts the fade and a second, later one finishes it.
    await tester.tap(find.text(l10n.skipButtonLabel));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('First stop'), findsNothing);
  });

  testWidgets('a target at the bottom puts the card above it', (tester) async {
    final target = GlobalKey();
    final l10n = await _open(
      tester,
      bottomBar: SizedBox(key: target, height: 62),
      steps: [
        TourStep(
          icon: Icons.home_outlined,
          title: 'Target stop',
          body: 'Body',
          points: const ['one', 'two', 'three'],
          targetKey: target,
        ),
      ],
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Target stop'), findsOneWidget);
    // The card sits above the bar it points at, with room for the arrow.
    final cardBottom = tester.getBottomLeft(find.text(l10n.tourDoneButton)).dy;
    final targetTop = tester.getTopLeft(find.byKey(target)).dy;
    expect(cardBottom, lessThan(targetTop));

    await tester.tap(find.text(l10n.tourDoneButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('Target stop'), findsNothing);
  });

  testWidgets('on a wide window a sidebar item gets the card beside it',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final target = GlobalKey();
    final l10n = await _open(
      tester,
      leftTarget: Padding(
        padding: const EdgeInsets.only(top: 120, left: 8),
        child: SizedBox(key: target, width: 200, height: 44),
      ),
      steps: [
        TourStep(
          icon: Icons.home_outlined,
          title: 'Side stop',
          body: 'Body',
          points: const ['one', 'two', 'three'],
          targetKey: target,
        ),
      ],
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Side stop'), findsOneWidget);
    // The card sits to the right of the item it points at...
    expect(
      tester.getTopLeft(find.text('Side stop')).dx,
      greaterThan(tester.getTopRight(find.byKey(target)).dx),
    );
    // ...and is level with it: the item's row falls between the card's title
    // and its last button, not above or below the card.
    final itemY = tester.getCenter(find.byKey(target)).dy;
    expect(tester.getTopLeft(find.text('Side stop')).dy, lessThan(itemY));
    expect(
      tester.getBottomLeft(find.text(l10n.tourDoneButton)).dy,
      greaterThan(itemY),
    );

    await tester.tap(find.text(l10n.tourDoneButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('Side stop'), findsNothing);
  });
}
