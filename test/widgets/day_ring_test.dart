import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/l10n/app_localizations.dart';
import 'package:meridian/models/domain.dart';
import 'package:meridian/theme/app_theme.dart';
import 'package:meridian/widgets/dashboard/day_ring.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _emptyDay = DayStats(
  total: 0,
  completed: 0,
  skipped: 0,
  actionable: 0,
  pct: 0,
  focusMinutes: 0,
  nextTask: null,
  productivityScore: 0,
);

const _busyDay = DayStats(
  total: 3,
  completed: 2,
  skipped: 0,
  actionable: 3,
  pct: 67,
  focusMinutes: 120,
  nextTask: null,
  productivityScore: 75,
);

const _task = Task(
  id: 't1',
  title: 'Morning Planning',
  category: TaskCategory.work,
  priority: TaskPriority.high,
  status: TaskStatus.completed,
  start: 540,
  duration: 60,
  notes: '',
  taskDate: '2026-09-29',
);

Widget _ringHost(DayStats stats,
    {List<Task> tasks = const [], Locale? locale, double textScale = 1.0}) {
  SharedPreferences.setMockInitialValues({});
  return ChangeNotifierProvider<ThemeController>.value(
    value: ThemeController(),
    child: MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          child: MeridianDayRingCard(tasks: tasks, stats: stats),
        ),
      ),
    ),
  );
}

Size _ringSize(WidgetTester tester) => tester.getSize(find.descendant(
    of: find.byType(MeridianDayRingCard), matching: find.byType(AspectRatio)));

void main() {
  testWidgets('MeridianDayRingCard renders without throwing exceptions',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final themeController = ThemeController();

    const stats = DayStats(
      total: 3,
      completed: 2,
      skipped: 0,
      actionable: 3,
      pct: 67,
      focusMinutes: 120,
      nextTask: null,
      productivityScore: 75,
    );

    const tasks = [
      Task(
        id: 't1',
        title: 'Morning Planning',
        category: TaskCategory.work,
        priority: TaskPriority.high,
        status: TaskStatus.completed,
        start: 540,
        duration: 60,
        notes: '',
        taskDate: '2026-09-29',
      ),
    ];

    await tester.pumpWidget(
      ChangeNotifierProvider<ThemeController>.value(
        value: themeController,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: MeridianDayRingCard(
                tasks: tasks,
                stats: stats,
              ),
            ),
          ),
        ),
      ),
    );

    // Initial frame pump
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(MeridianDayRingCard), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets('an empty day draws a compact ring, a busy day the full one',
      (WidgetTester tester) async {
    await tester.pumpWidget(_ringHost(_emptyDay));
    await tester.pump(const Duration(milliseconds: 200));
    final compact = _ringSize(tester).width;
    expect(compact, 176);

    await tester.pumpWidget(_ringHost(_busyDay, tasks: const [_task]));
    await tester.pump(const Duration(milliseconds: 200));
    expect(_ringSize(tester).width, greaterThan(compact));
  });

  testWidgets(
      'the ring explanation and colour key are one tap away, not always on screen',
      (WidgetTester tester) async {
    // The card is taller than the default 800x600 test screen, which put the
    // info button off-screen (y=801) so the tap never reached it. The real
    // dashboard scrolls; the test just needs a screen tall enough.
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    for (final stats in [_emptyDay, _busyDay]) {
      await tester.pumpWidget(_ringHost(stats));
      await tester.pump(const Duration(milliseconds: 200));

      // Hidden by default: no permanent block of instructions.
      expect(find.text('Now'), findsNothing);
      expect(find.textContaining('Inner arcs'), findsNothing);

      await tester.tap(find.byIcon(Icons.info_outline));
      // pumpAndSettle would never return: the ring card has an endless
      // pulse animation. The sheet animates in well under 500 ms.
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Now'), findsOneWidget);
      expect(find.textContaining('Inner arcs'), findsOneWidget);

      // Dismiss the sheet before the next stats value.
      await tester.tapAt(const Offset(10, 10));
      await tester.pump(const Duration(milliseconds: 500));
    }
  });

  testWidgets('compact ring centre text does not overflow with big fonts',
      (WidgetTester tester) async {
    for (final locale in const [Locale('en'), Locale('ar'), Locale('ru')]) {
      await tester.pumpWidget(
          _ringHost(_emptyDay, locale: locale, textScale: 2.0));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull, reason: locale.languageCode);
    }
  });
}
