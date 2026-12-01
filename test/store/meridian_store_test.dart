import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/models/domain.dart';
import 'package:meridian/store/meridian_store.dart';
import 'package:meridian/store/persistence.dart';
import 'package:meridian/utils/format_utils.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Store-level behaviour that the pure-function tests don't cover: what
/// actually happens to the task list when a repeating task is created,
/// topped up, partially deleted or stopped.
///
/// NotificationService is never initialised here, so every reminder call
/// the store makes is a guarded no-op (see its `_initialized` checks).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MeridianStore store;

  String dayOffset(int n) {
    final now = DateTime.now();
    return dayKey(DateTime(now.year, now.month, now.day + n));
  }

  NewTask newTask({String? repeat, String? date, String title = 'Gym'}) =>
      NewTask(
        title: title,
        category: TaskCategory.study,
        priority: TaskPriority.medium,
        status: TaskStatus.todo,
        start: 480,
        duration: 45,
        notes: '',
        taskDate: date ?? dayOffset(0),
        repeat: repeat,
      );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = MeridianStore();
    await store.init(); // hydrates (empty), enabling ensureRecurringInstances
  });

  tearDown(() => store.dispose()); // cancels the debounced-save/toast timers

  group('toast', () {
    test('shows and hides without notifying store listeners', () async {
      var storeNotifications = 0;
      store.addListener(() => storeNotifications++);

      store.notify(ToastKind.info, 'hello');
      expect(store.toast?.text, 'hello');
      expect(store.toastListenable.value, isNotNull);

      store.dismissToast();
      expect(store.toast, isNull);
      expect(storeNotifications, 0,
          reason: 'toasts must not rebuild every screen');
    });
  });

  group('addTask', () {
    test('a plain task adds exactly one task and no recurrence', () {
      store.addTask(newTask());
      expect(store.tasks, hasLength(1));
      expect(store.tasks.single.seriesId, isNull);
      expect(store.rawData.recurrences, isEmpty);
    });

    test('a daily task creates the first task plus 14 upcoming instances', () {
      store.addTask(newTask(repeat: 'daily'));
      expect(store.tasks, hasLength(15));
      expect(store.rawData.recurrences, hasLength(1));
      final sid = store.rawData.recurrences.single.id;
      expect(store.tasks.every((t) => t.seriesId == sid), isTrue);
      expect(store.tasks.map((t) => t.taskDate).toSet(), hasLength(15));
    });

    test('an unknown repeat value is treated as a normal task', () {
      store.addTask(newTask(repeat: 'hourly'));
      expect(store.tasks, hasLength(1));
      expect(store.rawData.recurrences, isEmpty);
    });

    test('derived stats follow the change (cache is invalidated)', () {
      expect(store.stats.total, 0);
      store.addTask(newTask());
      expect(store.stats.total, 1);
    });
  });

  group('ensureRecurringInstances', () {
    test('calling it again creates nothing new', () {
      store.addTask(newTask(repeat: 'daily'));
      final before = store.tasks.length;
      store.ensureRecurringInstances();
      store.ensureRecurringInstances();
      expect(store.tasks.length, before);
    });

    test('an instance the user deleted does not come back', () {
      store.addTask(newTask(repeat: 'daily'));
      final victim = store.tasks.firstWhere((t) => t.taskDate == dayOffset(5));
      store.deleteTask(victim.id);
      store.ensureRecurringInstances();
      expect(store.tasks.where((t) => t.taskDate == dayOffset(5)), isEmpty);
    });
  });

  group('stopRecurrence', () {
    test('removes later unstarted instances, keeps completed and earlier ones',
        () {
      store.addTask(newTask(repeat: 'daily'));
      final first = store.tasks.firstWhere((t) => t.taskDate == dayOffset(0));
      final done = store.tasks.firstWhere((t) => t.taskDate == dayOffset(2));
      store.toggleTaskComplete(done.id);

      store.stopRecurrence(first);

      expect(store.rawData.recurrences, isEmpty);
      final dates = store.tasks.map((t) => t.taskDate).toSet();
      expect(dates, {dayOffset(0), dayOffset(2)});
      expect(
          store.tasks
              .firstWhere((t) => t.taskDate == dayOffset(2))
              .status,
          TaskStatus.completed);
    });

    test('is a no-op for a task that is not part of a series', () {
      store.addTask(newTask());
      final before = store.tasks.length;
      store.stopRecurrence(store.tasks.single);
      expect(store.tasks.length, before);
    });
  });

  group('updateTask / toggleTaskComplete / deleteTask', () {
    test('moving a task later counts as a postponement and keeps the first date',
        () {
      store.addTask(newTask());
      final id = store.tasks.single.id;
      final original = store.tasks.single.taskDate;

      store.updateTask(id, (t) => t.copyWith(taskDate: dayOffset(1)));
      expect(store.tasks.single.postponedCount, 1);
      expect(store.tasks.single.originalDate, original);

      store.updateTask(id, (t) => t.copyWith(taskDate: dayOffset(3)));
      expect(store.tasks.single.postponedCount, 2);
      expect(store.tasks.single.originalDate, original);
    });

    test('moving a task earlier is not a postponement', () {
      store.addTask(newTask(date: dayOffset(2)));
      final id = store.tasks.single.id;
      store.updateTask(id, (t) => t.copyWith(taskDate: dayOffset(0)));
      expect(store.tasks.single.postponedCount, 0);
      expect(store.tasks.single.originalDate, isNull);
    });

    test('toggleTaskComplete flips back and forth', () {
      store.addTask(newTask());
      final id = store.tasks.single.id;
      store.toggleTaskComplete(id);
      expect(store.tasks.single.status, TaskStatus.completed);
      store.toggleTaskComplete(id);
      expect(store.tasks.single.status, TaskStatus.todo);
    });

    test('deleteTask removes only that task', () {
      store.addTask(newTask(title: 'A'));
      store.addTask(newTask(title: 'B'));
      final a = store.tasks.firstWhere((t) => t.title == 'A');
      store.deleteTask(a.id);
      expect(store.tasks.map((t) => t.title), ['B']);
    });
  });

  group('focusMinutesForTask', () {
    test('sums only the minutes logged against that task', () {
      store.logFocusSession('a', 25);
      store.logFocusSession('a', 25);
      store.logFocusSession('b', 10);
      store.logFocusSession(null, 40); // free session, no task

      expect(store.focusMinutesForTask('a'), 50);
      expect(store.focusMinutesForTask('b'), 10);
      expect(store.focusMinutesForTask('nobody'), 0);
    });

    test('logging a focus session never completes or changes the task', () {
      store.addTask(newTask());
      final id = store.tasks.single.id;
      store.dismissToast();

      store.logFocusSession(id, 25); // a full 25-minute session

      expect(store.tasks.single.status, TaskStatus.todo);
      expect(store.focusMinutesForTask(id), 25);
    });
  });

  group('rescheduleBlocks', () {
    test('moves several tasks in ONE change (one notification)', () {
      store.addTask(newTask(title: 'A'));
      store.addTask(newTask(title: 'B'));
      store.dismissToast();
      final a = store.tasks.firstWhere((t) => t.title == 'A');
      final b = store.tasks.firstWhere((t) => t.title == 'B');

      var notifications = 0;
      store.addListener(() => notifications++);
      store.rescheduleBlocks({
        a.id: (start: 600, duration: 45),
        b.id: (start: 700, duration: 30),
      });

      expect(notifications, 1);
      final a2 = store.tasks.firstWhere((t) => t.id == a.id);
      final b2 = store.tasks.firstWhere((t) => t.id == b.id);
      expect([a2.start, a2.duration], [600, 45]);
      expect([b2.start, b2.duration], [700, 30]);
    });

    test('an empty change does nothing and notifies nobody', () {
      store.addTask(newTask());
      store.dismissToast();
      var notifications = 0;
      store.addListener(() => notifications++);
      store.rescheduleBlocks({});
      expect(notifications, 0);
    });

    test('tasks that are not mentioned are left untouched', () {
      store.addTask(newTask(title: 'A'));
      store.addTask(newTask(title: 'B'));
      store.dismissToast();
      final a = store.tasks.firstWhere((t) => t.title == 'A');
      final before = store.tasks.firstWhere((t) => t.title == 'B');

      store.rescheduleBlocks({a.id: (start: 900, duration: 15)});

      final after = store.tasks.firstWhere((t) => t.title == 'B');
      expect([after.start, after.duration], [before.start, before.duration]);
    });
  });

  group('resetAllData / replaceAllData', () {
    test('reset clears content but keeps the person\'s settings', () {
      store.updateSettings((s) => s.copyWith(pomodoroFocus: 42));
      store.addTask(newTask(repeat: 'daily'));

      store.resetAllData();

      expect(store.tasks, isEmpty);
      expect(store.rawData.recurrences, isEmpty);
      expect(store.settings.pomodoroFocus, 42);
    });

    test('replaceAllData swaps in the imported data, recurrences included', () {
      store.addTask(newTask(title: 'old'));
      final imported = createEmptyData().copyWith(tasks: const [
        Task(
          id: 'imp1',
          title: 'imported',
          category: TaskCategory.work,
          priority: TaskPriority.high,
          status: TaskStatus.todo,
          start: 600,
          duration: 30,
          notes: '',
          taskDate: '2026-10-05',
        ),
      ]);
      store.replaceAllData(imported);
      expect(store.tasks.map((t) => t.title), ['imported']);
    });
  });

  group('Recurrence JSON', () {
    test('survives a toJson -> tryFromJson round trip', () {
      store.addTask(newTask(repeat: 'weekdays'));
      final original = store.rawData.recurrences.single;
      final back = Recurrence.tryFromJson(original.toJson());
      expect(back, isNotNull);
      expect(back!.id, original.id);
      expect(back.rule, 'weekdays');
      expect(back.generatedThrough, original.generatedThrough);
      expect(back.template.title, 'Gym');
    });

    test('a malformed entry is dropped instead of throwing', () {
      expect(Recurrence.tryFromJson({'id': 'x', 'rule': 'daily'}), isNull);
      expect(
          Recurrence.tryFromJson({
            'id': 'x',
            'rule': 'fortnightly',
            'startDate': '2026-10-01',
            'template': <String, dynamic>{},
          }),
          isNull);
    });
  });
}
