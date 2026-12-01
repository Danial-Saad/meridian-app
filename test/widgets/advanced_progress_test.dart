import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/analysis/analytics_charts.dart';
import 'package:meridian/l10n/app_localizations.dart';
import 'package:meridian/theme/app_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _host({required bool hasHabits}) {
  SharedPreferences.setMockInitialValues({});
  return ChangeNotifierProvider<ThemeController>.value(
    value: ThemeController(),
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: AdvancedProgressOverview(
            completed: 1,
            total: 1,
            habitConsistency: 0,
            hasHabits: hasHabits,
            plannedMinutes: 60,
            actualMinutes: 60,
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('with habits the consistency row is shown', (tester) async {
    await tester.pumpWidget(_host(hasHabits: true));
    await tester.pump();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(AdvancedProgressOverview)))!;
    expect(find.text(l10n.avgHabitConsistencyLabel), findsOneWidget);
  });

  testWidgets('with no habits the misleading 0% row is left out',
      (tester) async {
    await tester.pumpWidget(_host(hasHabits: false));
    await tester.pump();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(AdvancedProgressOverview)))!;
    expect(find.text(l10n.avgHabitConsistencyLabel), findsNothing);
    // The other two bars are still there.
    expect(find.text(l10n.plannedVsCompletedLabel(1, 1)), findsOneWidget);
  });
}
