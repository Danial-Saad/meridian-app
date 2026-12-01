import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/analysis/consistency_heatmap_card.dart';
import 'package:meridian/l10n/app_localizations.dart';
import 'package:meridian/models/domain.dart';
import 'package:meridian/store/meridian_store.dart';
import 'package:meridian/theme/app_theme.dart';
import 'package:meridian/utils/format_utils.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _host(MeridianStore store) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ThemeController>.value(value: ThemeController()),
      ChangeNotifierProvider<MeridianStore>.value(value: store),
    ],
    child: const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: ConsistencyHeatmapCard(),
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('renders ConsistencyHeatmapCard and its key elements', (tester) async {
    final store = MeridianStore();
    await store.init();

    await tester.pumpWidget(_host(store));
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(tester.element(find.byType(ConsistencyHeatmapCard)))!;
    expect(find.text(l10n.consistencyHeatmapTitle), findsOneWidget);
    expect(find.text(l10n.currentStreakLabel), findsOneWidget);
    expect(find.text(l10n.longestStreakLabel), findsOneWidget);
    expect(find.text(l10n.activeDaysLabel), findsOneWidget);
    expect(find.text(l10n.consistencyRateLabel), findsOneWidget);
    expect(find.text(l10n.weeksOption16), findsOneWidget);
    expect(find.text(l10n.weeksOption26), findsOneWidget);
    expect(find.text(l10n.weeksOption52), findsOneWidget);
  });

  testWidgets('switching weeks toggle updates view', (tester) async {
    final store = MeridianStore();
    await store.init();

    await tester.pumpWidget(_host(store));
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(tester.element(find.byType(ConsistencyHeatmapCard)))!;
    // Tap on 16W
    await tester.tap(find.text(l10n.weeksOption16));
    await tester.pumpAndSettle();

    // Tap on 52W
    await tester.tap(find.text(l10n.weeksOption52));
    await tester.pumpAndSettle();
  });

  testWidgets('shows positive streak when user has completed tasks', (tester) async {
    final store = MeridianStore();
    await store.init();

    final today = dayKey(DateTime.now());
    store.addTask(NewTask(
      title: 'Workout',
      category: TaskCategory.health,
      priority: TaskPriority.high,
      status: TaskStatus.completed,
      start: 540,
      duration: 45,
      notes: '',
      taskDate: today,
    ));

    await tester.pumpWidget(_host(store));
    await tester.pumpAndSettle();

    expect(find.text('1d'), findsAtLeast(1));

    await tester.pump(const Duration(seconds: 4));
    store.dispose();
  });
}
