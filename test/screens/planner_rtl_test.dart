import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/l10n/app_localizations.dart';
import 'package:meridian/models/domain.dart';
import 'package:meridian/screens/planner_screen.dart';
import 'package:meridian/store/meridian_store.dart';
import 'package:meridian/theme/app_theme.dart';
import 'package:meridian/utils/format_utils.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _title = 'Study block';

Future<AppLocalizations> _pump(WidgetTester tester, Locale locale) async {
  SharedPreferences.setMockInitialValues({});
  final store = MeridianStore();
  addTearDown(store.dispose);
  store.addTask(NewTask(
    title: _title,
    category: TaskCategory.study,
    priority: TaskPriority.medium,
    status: TaskStatus.todo,
    start: 10 * 60,
    duration: 60,
    notes: '',
    taskDate: dayKey(DateTime.now()),
  ));
  store.dismissToast(); // cancel the toast's pending timer

  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeController>.value(value: ThemeController()),
        ChangeNotifierProvider<MeridianStore>.value(value: store),
      ],
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: PlannerScreen(onSlotClick: (_, __) {})),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
  return AppLocalizations.of(tester.element(find.byType(PlannerScreen)))!;
}

/// The block's own bounds: the nearest GestureDetector around its title.
Rect _blockRect(WidgetTester tester) => tester.getRect(find
    .ancestor(of: find.text(_title), matching: find.byType(GestureDetector))
    .first);

void main() {
  testWidgets('English (LTR): hour labels on the left, blocks start after them',
      (tester) async {
    final l10n = await _pump(tester, const Locale('en'));
    final label = tester.getRect(find.text('10 ${l10n.periodAm}'));
    final block = _blockRect(tester);

    expect(label.right, lessThanOrEqualTo(block.left),
        reason: 'a block must not run underneath the hour labels');
  });

  testWidgets(
      'Arabic (RTL): the layout is mirrored, labels on the right and blocks end before them',
      (tester) async {
    final l10n = await _pump(tester, const Locale('ar'));
    final label = tester.getRect(find.text('10 ${l10n.periodAm}'));
    final block = _blockRect(tester);

    // Before the fix the blocks kept their physical left offset, so in RTL
    // they were drawn on top of the labels (and over the now-line).
    expect(label.left, greaterThanOrEqualTo(block.right),
        reason: 'in RTL the block must stay left of the hour labels');
  });

  testWidgets('hour labels use the localized period word, not a fixed AM/PM',
      (tester) async {
    final l10n = await _pump(tester, const Locale('ar'));
    expect(find.text('10 ${l10n.periodAm}'), findsOneWidget);
    expect(find.text('10AM'), findsNothing);
    expect(find.text('10 AM'), findsNothing);
  });
}
