import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/l10n/app_localizations.dart';
import 'package:meridian/theme/app_theme.dart';
import 'package:meridian/widgets/shell/desktop_shell.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<DesktopDestination> _destinations() => [
      for (var i = 0; i < 8; i++)
        DesktopDestination(
          icon: Icons.circle_outlined,
          selectedIcon: Icons.circle,
          label: 'Page $i',
          itemKey: GlobalKey(),
          maxContentWidth: 800,
        ),
    ];

Future<AppLocalizations> _pump(
  WidgetTester tester, {
  required int index,
  Size size = const Size(1400, 900),
  ValueChanged<int>? onSelect,
  VoidCallback? onNewTask,
  VoidCallback? onTour,
  VoidCallback? onToggleFullScreen,
  bool isFullScreen = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider<ThemeController>.value(
      value: ThemeController(),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: DesktopShell(
            destinations: _destinations(),
            index: index,
            onSelect: onSelect ?? (_) {},
            onNewTask: onNewTask ?? () {},
            onTour: onTour ?? () {},
            onToggleFullScreen: onToggleFullScreen,
            isFullScreen: isFullScreen,
            body: const Center(child: Text('PAGE BODY')),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return AppLocalizations.of(tester.element(find.text('PAGE BODY')))!;
}

void main() {
  testWidgets('a wide window lists every destination and shows the page',
      (tester) async {
    await _pump(tester, index: 0);

    expect(find.text('PAGE BODY'), findsOneWidget);
    for (var i = 1; i < 8; i++) {
      expect(find.text('Page $i'), findsOneWidget);
    }
    // The current page is named twice: its sidebar item and the page header.
    expect(find.text('Page 0'), findsNWidgets(2));
  });

  testWidgets('tapping a sidebar item selects it', (tester) async {
    final picked = <int>[];
    await _pump(tester, index: 0, onSelect: picked.add);

    await tester.tap(find.text('Page 3'));
    await tester.pump();
    expect(picked, [3]);
  });

  testWidgets('New task and the guide button call back', (tester) async {
    var newTasks = 0;
    var tours = 0;
    final l10n = await _pump(
      tester,
      index: 0,
      onNewTask: () => newTasks++,
      onTour: () => tours++,
    );

    await tester.tap(find.text(l10n.newTaskModalTitle));
    await tester.tap(find.text(l10n.tourStartButton));
    expect(newTasks, 1);
    expect(tours, 1);
  });

  testWidgets('a narrower window shrinks the sidebar to icons', (tester) async {
    await _pump(tester, index: 0, size: const Size(1000, 800));

    // Only the page header carries a label now.
    expect(find.text('Page 0'), findsOneWidget);
    expect(find.text('Page 3'), findsNothing);
  });

  testWidgets('the full-screen button only exists when it is offered',
      (tester) async {
    await _pump(tester, index: 0);
    expect(find.byIcon(Icons.fullscreen), findsNothing);

    var toggles = 0;
    await _pump(tester, index: 0, onToggleFullScreen: () => toggles++);
    expect(find.byIcon(Icons.fullscreen), findsOneWidget);
    await tester.tap(find.byIcon(Icons.fullscreen));
    expect(toggles, 1);
  });

  testWidgets('in full screen the button offers a way out', (tester) async {
    await _pump(
      tester,
      index: 0,
      onToggleFullScreen: () {},
      isFullScreen: true,
    );
    expect(find.byIcon(Icons.fullscreen_exit), findsOneWidget);
    expect(find.byIcon(Icons.fullscreen), findsNothing);
  });
}
