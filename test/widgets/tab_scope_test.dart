import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/models/domain.dart';
import 'package:meridian/store/meridian_store.dart';
import 'package:meridian/utils/format_utils.dart';
import 'package:meridian/widgets/shared/tab_scope.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

NewTask _task(String title) => NewTask(
      title: title,
      category: TaskCategory.study,
      priority: TaskPriority.medium,
      status: TaskStatus.todo,
      start: 480,
      duration: 30,
      notes: '',
      taskDate: dayKey(DateTime.now()),
    );

void main() {
  testWidgets(
      'a hidden tab skips store rebuilds and catches up when it is shown',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = MeridianStore();
    addTearDown(store.dispose);

    var visibleBuilds = 0;
    var hiddenBuilds = 0;
    final secondTabShown = ValueNotifier<bool>(false);
    addTearDown(secondTabShown.dispose);

    Widget probe(VoidCallback onBuild) => Builder(builder: (context) {
          watchActiveStore(context);
          onBuild();
          return const SizedBox();
        });

    await tester.pumpWidget(
      ChangeNotifierProvider<MeridianStore>.value(
        value: store,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: ValueListenableBuilder<bool>(
            valueListenable: secondTabShown,
            builder: (_, shown, __) => Column(children: [
              TabScope(active: true, child: probe(() => visibleBuilds++)),
              TabScope(active: shown, child: probe(() => hiddenBuilds++)),
            ]),
          ),
        ),
      ),
    );
    expect(visibleBuilds, 1);
    expect(hiddenBuilds, 1);

    // A store change: the visible tab rebuilds, the hidden one does not.
    store.addTask(_task('first'));
    // addTask raises a toast with a 2.8s timer; cancel it so no timer is
    // left pending when the test ends.
    store.dismissToast();
    await tester.pump();
    expect(visibleBuilds, greaterThan(1));
    expect(hiddenBuilds, 1);

    // Showing the hidden tab rebuilds it so it can read the latest data.
    secondTabShown.value = true;
    await tester.pump();
    expect(hiddenBuilds, greaterThan(1));

    // Once shown, it follows store changes like any other screen.
    final before = hiddenBuilds;
    store.addTask(_task('second'));
    // addTask raises a toast with a 2.8s timer; cancel it so no timer is
    // left pending when the test ends.
    store.dismissToast();
    await tester.pump();
    expect(hiddenBuilds, greaterThan(before));
  });

  testWidgets('without a TabScope the screen behaves as it always did',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = MeridianStore();
    addTearDown(store.dispose);

    var builds = 0;
    await tester.pumpWidget(
      ChangeNotifierProvider<MeridianStore>.value(
        value: store,
        child: Builder(builder: (context) {
          watchActiveStore(context);
          builds++;
          return const SizedBox();
        }),
      ),
    );
    final before = builds;
    store.addTask(_task('x'));
    // addTask raises a toast with a 2.8s timer; cancel it so no timer is
    // left pending when the test ends.
    store.dismissToast();
    await tester.pump();
    expect(builds, greaterThan(before));
  });
}
