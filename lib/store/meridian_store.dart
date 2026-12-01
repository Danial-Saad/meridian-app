import 'dart:async';
import 'dart:io' as dart_io;
import 'package:flutter/foundation.dart';
import '../l10n/app_localizations.dart';
import '../models/domain.dart';
import '../services/notification_service.dart';
import '../utils/format_utils.dart';
import 'habit_math.dart';
import 'history.dart';
import 'persistence.dart';
import 'recurrence.dart';

DayStats _computeStats(List<Task> tasksForDay, int focusMinutesFromSessions) {
  final completed =
      tasksForDay.where((t) => t.status == TaskStatus.completed).length;
  final total = tasksForDay.length;
  final skipped =
      tasksForDay.where((t) => t.status == TaskStatus.skipped).length;
  final focusFromTasks = tasksForDay
      .where((t) => t.status == TaskStatus.completed)
      .fold<int>(0, (s, t) => s + t.duration);
  final focusMinutes = focusFromTasks + focusMinutesFromSessions;

  final upcoming = tasksForDay
      .where((t) =>
          t.status != TaskStatus.completed && t.status != TaskStatus.skipped)
      .toList()
    ..sort((a, b) => a.start.compareTo(b.start));
  final nextTask = upcoming.isNotEmpty ? upcoming.first : null;

  final actionable = total - skipped;
  final productivityScore = actionable > 0
      ? clampInt(
          (((completed / actionable) * 70) +
                  ((focusMinutes / 240).clamp(0, 1) * 30))
              .round(),
          0,
          100,
        )
      : 0;

  return DayStats(
    completed: completed,
    total: total,
    skipped: skipped,
    actionable: actionable,
    pct: actionable > 0 ? ((completed / actionable) * 100).round() : 0,
    focusMinutes: focusMinutes,
    nextTask: nextTask,
    productivityScore: productivityScore,
  );
}

@visibleForTesting
DayStats computeStatsForTesting(List<Task> tasksForDay, int focusMinutesFromSessions) =>
    _computeStats(tasksForDay, focusMinutesFromSessions);

@visibleForTesting
List<HabitWithStats> computeHabitStatsForTesting(List<Habit> habits) =>
    _computeHabitStats(habits);

List<HabitWithStats> _computeHabitStats(List<Habit> habits) {
  return habits.map((h) {
    var streak = 0;
    var cursor = DateTime.now();

    // إذا لم تنجز العادة اليوم، ابدأ الفحص من الأمس للحفاظ على السلسلة
    if (h.logs[dayKey(cursor)] != true) {
      cursor = addDays(cursor, -1);
    }

    while (h.logs[dayKey(cursor)] == true) {
      streak++;
      cursor = addDays(cursor, -1);
    }

    final sortedDates = h.logs.keys.map(parseDayKey).toList()
      ..sort((a, b) => a.compareTo(b));
    var best = 0;
    var run = 0;
    DateTime? prev;
    for (final d in sortedDates) {
      if (prev != null && daysBetween(prev, d) == 1) {
        run++;
      } else {
        run = 1;
      }
      if (run > best) best = run;
      prev = d;
    }

    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final last30 = List<bool>.generate(30, (i) {
      final d = addDays(todayDate, -(29 - i));
      return h.logs[dayKey(d)] == true;
    });
    final last7 = last30.sublist(last30.length - 7);

    // The percentages come from the shared rule in habit_math.dart, so the
    // card, the calendar and Analytics can't drift apart:
    //  - age-aware: a habit created 3 days ago is judged on 3 days, not 30
    //    (BUG FIX kept from before: it used to divide by a flat 30, so a
    //    perfect first 3 days read as "10%");
    //  - today is only counted once it is done. While it is still open it is
    //    neither a hit nor a miss, so a perfect habit no longer shows 97%
    //    every morning until the button is pressed.
    // The last 30 / last 7 days, ending today.
    final monthly = habitRateForRange(
        logs: h.logs,
        createdDate: h.createdDate,
        today: todayDate,
        from: addDays(todayDate, -29),
        to: todayDate);
    final weekly = habitRateForRange(
        logs: h.logs,
        createdDate: h.createdDate,
        today: todayDate,
        from: addDays(todayDate, -6),
        to: todayDate);

    return HabitWithStats(
      habit: h,
      streak: streak,
      best: best,
      completionRate: monthly.percent,
      last30: last30,
      last7: last7,
      weeklyRate: weekly.percent,
      weeklyCompletedDays: weekly.done,
      weeklyWindowDays: weekly.window,
      monthlyCompletedDays: monthly.done,
      monthlyWindowDays: monthly.window,
    );
  }).toList();
}

class MeridianStore extends ChangeNotifier {
  MeridianData _data = createEmptyData();
  bool _hydrated = false;
  bool _isFreshInstall = false;
  // PERF: the toast lives in its own ValueNotifier instead of going through
  // notifyListeners(). AppShell keeps every tab alive in an IndexedStack, so
  // each store-wide notification rebuilt *all* screens — and a single toast
  // caused two of them (show, then auto-hide 2.8s later) even though no task
  // or habit had changed. Only _ToastLayer listens to this.
  final ValueNotifier<ToastState?> toastListenable =
      ValueNotifier<ToastState?>(null);
  Timer? _saveTimer;
  Timer? _toastTimer;

  // Bumped on every notifyListeners(). Lets a tab that is not on screen skip
  // rebuilds and still know it is out of date when it is shown again (see
  // widgets/shared/tab_scope.dart).
  int _revision = 0;
  int get revision => _revision;

  @override
  void notifyListeners() {
    _revision++;
    super.notifyListeners();
  }

  // Kept up to date by AppShell's build() on every rebuild (including
  // locale changes), so store methods deep in the data layer — with no
  // BuildContext of their own — can still produce a localized toast
  // message. Deliberately nullable: a handful of very-early calls (e.g.
  // the corrupted-data-recovery toast in _doInit, which can fire before
  // the first frame) may race ahead of the first setLocalizations call,
  // so every use below falls back to English rather than crashing.
  AppLocalizations? l10n;
  void setLocalizations(AppLocalizations value) {
    l10n = value;
  }

  DayStats? _statsCache;
  List<HabitWithStats>? _habitsCache;
  List<HistoryDay>? _historyCache;
  String? _cachedDayKey;

  void _invalidateDerivedCache() {
    _statsCache = null;
    _habitsCache = null;
    _historyCache = null;
  }

  void _refreshDayKeyIfNeeded() {
    final today = dayKey(DateTime.now());
    if (_cachedDayKey != today) {
      _cachedDayKey = today;
      _invalidateDerivedCache();
    }
  }

  // The calendar day the app last confirmed it was showing (set at load, then
  // on every resume). Separate from _cachedDayKey on purpose: that one is
  // bumped by whichever widget happens to read a getter first, so it can't
  // tell the *other* tabs that the day rolled over underneath them.
  String? _dayAtLastResume;

  /// Called when the app comes back to the foreground. If midnight passed while
  /// it was away, drops the day-dependent caches and tells every screen to
  /// rebuild, so "today" squares turn into ✕ / the percentages re-settle
  /// without needing a restart. A no-op on the same day.
  void refreshIfDayChanged() {
    if (!_hydrated) return;
    final today = dayKey(DateTime.now());
    final previous = _dayAtLastResume;
    _dayAtLastResume = today;
    if (previous == null || previous == today) return;
    _invalidateDerivedCache();
    notifyListeners();
  }

  MeridianData get rawData => _data;
  bool get hydrated => _hydrated;
  bool get isFreshInstall => _isFreshInstall;
  ToastState? get toast => toastListenable.value;

  List<Task> get tasks => _data.tasks;
  List<UserResource> get resources => _data.resources;
  UserSettings get settings => _data.settings;
  List<FocusLogEntry> get focusLog => _data.focusLog;
  Map<String, DailyReview> get reviews => _data.reviews;

  List<Task> get todaysTasks {
    final key = dayKey(DateTime.now());
    return _data.tasks.where((t) => t.taskDate == key).toList();
  }

  int get _todaysFocusMinutes {
    final key = dayKey(DateTime.now());
    return _data.focusLog
        .where((f) => dayKey(DateTime.fromMillisecondsSinceEpoch(f.at)) == key)
        .fold<int>(0, (s, f) => s + f.minutes);
  }

  DayStats get stats {
    _refreshDayKeyIfNeeded();
    return _statsCache ??= _computeStats(todaysTasks, _todaysFocusMinutes);
  }

  List<HabitWithStats> get habits {
    _refreshDayKeyIfNeeded();
    return _habitsCache ??= _computeHabitStats(_data.habits);
  }

  List<HistoryDay> get history {
    _refreshDayKeyIfNeeded();
    return _historyCache ??= buildHistory(_data.tasks, _data.focusLog);
  }

  bool get hasAnyData =>
      _data.tasks.isNotEmpty ||
      _data.habits.isNotEmpty ||
      _data.resources.isNotEmpty;

  Future<void>? _initFuture;

  Future<void> init() => _initFuture ??= _doInit();

  Future<void> _doInit() async {
    final result = await loadData();
    _data = result.data;
    _isFreshInstall = result.isFresh;
    _hydrated = true;
    _dayAtLastResume = dayKey(DateTime.now());
    _invalidateDerivedCache();
    if (result.recoveredFromCorruption) {
      notify(ToastKind.error,
          l10n?.dataCorruptedRecoveredToast ??
              "Your saved data couldn't be read and was reset. If you have a backup, you can restore it from Settings.");
    }
    notifyListeners();
    // Top up repeating tasks for the next two weeks (no-op if none).
    ensureRecurringInstances();
  }

  void _scheduleSave() {
    if (!_hydrated) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 150), () async {
      final ok = await saveData(_data);
      if (!ok) {
        notify(ToastKind.error,
            l10n?.saveFailedToast ??
                "Couldn't save your changes — your device may be low on storage.");
      }
    });
  }

  void _setData(MeridianData next) {
    _data = next;
    _invalidateDerivedCache();
    _scheduleSave();
    notifyListeners();
  }

  void notify(ToastKind kind, String text) {
    toastListenable.value = ToastState(kind: kind, text: text, key: uid());
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(milliseconds: 2800), () {
      toastListenable.value = null;
    });
  }

  void dismissToast() {
    _toastTimer?.cancel();
    toastListenable.value = null;
  }

  /* ---- Tasks ---- */
  void addTask(NewTask task) {
    final seriesId = (task.repeat != null && kRepeatRules.contains(task.repeat))
        ? uid()
        : null;
    final t = Task(
      id: uid(),
      title: task.title,
      category: task.category,
      priority: task.priority,
      status: task.status,
      start: task.start,
      duration: task.duration,
      notes: task.notes,
      taskDate: task.taskDate,
      link: task.link,
      subtasks: task.subtasks,
      seriesId: seriesId,
      customCategoryId: task.customCategoryId,
    );
    if (seriesId != null) {
      final rec = Recurrence(
        id: seriesId,
        rule: task.repeat!,
        startDate: task.taskDate,
        generatedThrough: task.taskDate,
        template: t,
      );
      final batch = generateRecurringInstances(rec, DateTime.now(), uid);
      _setData(_data.copyWith(
        tasks: [..._data.tasks, t, ...batch.tasks],
        recurrences: [..._data.recurrences, batch.recurrence],
      ));
      if (_data.settings.taskRemindersEnabled) {
        for (final x in batch.tasks) {
          NotificationService.scheduleTaskReminder(x);
        }
      }
    } else {
      _setData(_data.copyWith(tasks: [..._data.tasks, t]));
    }
    notify(ToastKind.success, l10n?.itemAddedToDayToast(task.title) ?? '"${task.title}" added to your day');
    // NOTIFICATIONS SYSTEM: fire-and-forget, same pattern _scheduleSave()
    // already uses for its own async side effect — scheduleTaskReminder
    // itself checks the taskRemindersEnabled setting isn't this store's
    // job to gate; see the call site's own no-op-if-not-ready guards.
    if (_data.settings.taskRemindersEnabled) NotificationService.scheduleTaskReminder(t);
  }

  /// Generates any missing instances of repeating tasks up to the horizon.
  /// Safe to call repeatedly (launch, app resume): see
  /// [generateRecurringInstances] for why nothing is ever duplicated.
  void ensureRecurringInstances() {
    if (!_hydrated || _data.recurrences.isEmpty) return;
    final now = DateTime.now();
    final fresh = <Task>[];
    final updated = <Recurrence>[];
    var changed = false;
    for (final r in _data.recurrences) {
      final batch = generateRecurringInstances(r, now, uid);
      fresh.addAll(batch.tasks);
      updated.add(batch.recurrence);
      if (batch.tasks.isNotEmpty ||
          batch.recurrence.generatedThrough != r.generatedThrough) {
        changed = true;
      }
    }
    if (!changed) return;
    _setData(_data.copyWith(
      tasks: [..._data.tasks, ...fresh],
      recurrences: updated,
    ));
    if (_data.settings.taskRemindersEnabled) {
      for (final t in fresh) {
        NotificationService.scheduleTaskReminder(t);
      }
    }
  }

  /// Ends a repeating series from [task] onward: the rule is removed and
  /// the not-yet-started future instances are deleted. Past and completed
  /// instances are left untouched.
  void stopRecurrence(Task task) {
    final sid = task.seriesId;
    if (sid == null) return;
    final doomed = _data.tasks
        .where((x) =>
            x.seriesId == sid &&
            x.taskDate.compareTo(task.taskDate) > 0 &&
            x.status == TaskStatus.todo)
        .map((x) => x.id)
        .toSet();
    _setData(_data.copyWith(
      tasks: _data.tasks.where((x) => !doomed.contains(x.id)).toList(),
      recurrences: _data.recurrences.where((r) => r.id != sid).toList(),
    ));
    for (final id in doomed) {
      NotificationService.cancelTaskReminder(id);
    }
    notify(ToastKind.info,
        l10n?.repeatStoppedToast ?? 'Repeating stopped');
  }

  void updateTask(String id, Task Function(Task) patch) {
    _setData(_data.copyWith(
      tasks: _data.tasks.map((t) {
        if (t.id != id) return t;

        var updatedTask = patch(t);
        if (updatedTask.taskDate.compareTo(t.taskDate) > 0) {
          updatedTask = updatedTask.copyWith(
            postponedCount: t.postponedCount + 1,
            // FEATURE (Analytics Feature 2 — delay *amount*, not just a
            // count): only set the very first time this task is ever
            // postponed (`t.originalDate == null`). A second or third
            // postponement leaves it alone, so it always holds the true
            // original date rather than the most recent "previous" one —
            // the gap between this and wherever `taskDate` ends up is the
            // *total* delay accumulated across every reschedule.
            originalDate: t.originalDate ?? t.taskDate,
          );
        }

        // An edit can move the date/time, change the title, or complete/
        // skip the task — rescheduling (which itself cancels if the new
        // time has passed or the task is done) covers all of those from
        // one call, keyed on the same deterministic per-task id so this
        // always replaces rather than stacking a duplicate.
        if (_data.settings.taskRemindersEnabled) {
          NotificationService.scheduleTaskReminder(updatedTask);
        }

        return updatedTask;
      }).toList(),
    ));
  }

  /// Moves/resizes several tasks in ONE change (one save, one rebuild, one
  /// reminder reschedule each). The Planner uses it so that dropping a block
  /// onto the next ones also slides those along (see pushFollowing).
  void rescheduleBlocks(Map<String, ({int start, int duration})> changes) {
    if (changes.isEmpty) return;
    _setData(_data.copyWith(
      tasks: _data.tasks.map((t) {
        final change = changes[t.id];
        if (change == null) return t;
        final updated =
            t.copyWith(start: change.start, duration: change.duration);
        if (_data.settings.taskRemindersEnabled) {
          NotificationService.scheduleTaskReminder(updated);
        }
        return updated;
      }).toList(),
    ));
  }

  void deleteTask(String id) {
    final t = _data.tasks
        .where((x) => x.id == id)
        .cast<Task?>()
        .firstWhere((x) => true, orElse: () => null);
    _setData(
        _data.copyWith(tasks: _data.tasks.where((x) => x.id != id).toList()));
    if (t != null) notify(ToastKind.info, l10n?.itemRemovedToast(t.title) ?? '"${t.title}" removed');
    NotificationService.cancelTaskReminder(id);
  }

  void toggleTaskComplete(String id) {
    bool markedComplete = false;
    String? taskTitle;
    Task? toggled;

    final newTasks = _data.tasks.map((t) {
      if (t.id != id) return t;
      final nextStatus = t.status == TaskStatus.completed
          ? TaskStatus.todo
          : TaskStatus.completed;

      if (nextStatus == TaskStatus.completed) {
        markedComplete = true;
        taskTitle = t.title;
      }
      toggled = t.copyWith(status: nextStatus);
      return toggled!;
    }).toList();

    _setData(_data.copyWith(tasks: newTasks));

    if (markedComplete) notify(ToastKind.success, l10n?.taskCompleteToast(taskTitle ?? '') ?? '"$taskTitle" complete');
    // Completing cancels (nothing left to remind about); un-completing
    // (toggled back to todo) reschedules if the reminder window hasn't
    // already passed — scheduleTaskReminder's own guards handle both
    // outcomes from this one call.
    if (toggled != null && _data.settings.taskRemindersEnabled) {
      NotificationService.scheduleTaskReminder(toggled!);
    }
  }

  /* ---- Focus sessions ---- */
  /// Total minutes of Focus Mode ever logged against one task (all days).
  /// Lets the Focus screen show real progress on long tasks and decide
  /// whether "Finish task" needs a confirmation.
  int focusMinutesForTask(String taskId) => _data.focusLog
      .where((f) => f.taskId == taskId)
      .fold<int>(0, (sum, f) => sum + f.minutes);

  void logFocusSession(String? taskId, int minutes) {
    _setData(_data.copyWith(focusLog: [
      ..._data.focusLog,
      FocusLogEntry(
          taskId: taskId,
          minutes: minutes,
          at: DateTime.now().millisecondsSinceEpoch),
    ]));
  }

  /* ---- Habits ---- */
  /// [silent] skips the "added" toast — used by onboarding, which creates
  /// the chosen starter habits in one go and shouldn't stack N toasts.
  void addHabit(NewHabit habit, {bool silent = false}) {
    final h = Habit(
        id: uid(),
        name: habit.name,
        emoji: habit.emoji,
        color: habit.color,
        logs: const {},
        reminderTime: habit.reminderTime,
        createdDate: habit.createdDate,
        goalStart: habit.goalStart,
        goalDays: habit.goalDays);
    _setData(_data.copyWith(habits: [..._data.habits, h]));
    if (!silent) {
      notify(ToastKind.success, l10n?.habitAddedToast(habit.name) ?? '"${habit.name}" added to your habits');
    }
    if (_data.settings.habitRemindersEnabled && !h.paused) NotificationService.scheduleHabitReminder(h);
  }

  void updateHabit(String id, Habit Function(Habit) patch) {
    Habit? patched;
    _setData(_data.copyWith(
      habits: _data.habits.map((h) {
        if (h.id != id) return h;
        patched = patch(h);
        return patched!;
      }).toList(),
    ));
    if (patched == null) return;
    if (_data.settings.habitRemindersEnabled && !patched!.paused) {
      NotificationService.scheduleHabitReminder(patched!);
    } else {
      NotificationService.cancelHabitReminder(id);
    }
  }

  // Pausing stops reminders immediately (regardless of the global
  // Settings toggle) and hides the habit from the Dashboard's "what's
  // left today" list, but keeps its logs, streak, and completion history
  // untouched — resuming picks back up exactly where it left off.
  void toggleHabitPaused(String id) {
    updateHabit(id, (h) => h.copyWith(paused: !h.paused));
  }

  void deleteHabit(String id) {
    final h = _data.habits
        .where((x) => x.id == id)
        .cast<Habit?>()
        .firstWhere((x) => true, orElse: () => null);
    _setData(
        _data.copyWith(habits: _data.habits.where((x) => x.id != id).toList()));
    if (h != null) notify(ToastKind.info, l10n?.itemRemovedToast(h.name) ?? '"${h.name}" removed');
    NotificationService.cancelHabitReminder(id);
  }

  void toggleHabitToday(String id) {
    final today = dayKey(DateTime.now());
    bool markedDone = false;
    String? habitEmoji;
    String? habitName;

    final newHabits = _data.habits.map((h) {
      if (h.id != id) return h;
      final logs = Map<String, bool>.from(h.logs);
      final wasDone = logs[today] == true;
      if (wasDone) {
        logs.remove(today);
      } else {
        logs[today] = true;
        markedDone = true;
        habitEmoji = h.emoji;
        habitName = h.name;
      }
      return h.copyWith(logs: logs);
    }).toList();

    _setData(_data.copyWith(habits: newHabits));

    if (markedDone) {
      notify(ToastKind.success,
          l10n?.habitLoggedTodayToast(habitEmoji ?? '', habitName ?? '') ??
              '$habitEmoji "$habitName" logged for today');
    }
  }

  /// Flips one past (or present) day of a habit between done and not done —
  /// how the monthly calendar lets someone fix a day they forgot to tick, or
  /// ticked by mistake. Days after today and days before the habit existed
  /// are ignored (see [habitDayIsEditable]); a log that already exists on such
  /// a day can still be removed. Streak, percentages, the Dashboard and
  /// Analytics all recompute from `logs`, so nothing else needs touching.
  ///
  /// Deliberately silent (no toast): the calendar is a bottom sheet, which
  /// covers the toast layer, and the square itself changes in front of the
  /// person. Tapping again undoes it.
  void toggleHabitDay(String id, DateTime day) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final key = dayKey(day);
    var changed = false;

    final newHabits = _data.habits.map((h) {
      if (h.id != id) return h;
      final state = habitDayState(
          logs: h.logs, createdDate: h.createdDate, day: day, today: today);
      if (!habitDayIsEditable(state)) return h;
      final logs = Map<String, bool>.from(h.logs);
      if (state == HabitDayState.done) {
        logs.remove(key);
      } else {
        logs[key] = true;
      }
      changed = true;
      return h.copyWith(logs: logs);
    }).toList();

    if (!changed) return;
    _setData(_data.copyWith(habits: newHabits));
  }

  /* ---- Resources ---- */
  void addResource(UserResource resource) {
    _setData(_data.copyWith(resources: [..._data.resources, resource]));
    notify(ToastKind.success, l10n?.resourceAddedToast(resource.title) ?? '"${resource.title}" added to resources');
  }

  void updateResource(String id, UserResource Function(UserResource) patch) {
    _setData(_data.copyWith(
      resources: _data.resources.map((r) => r.id == id ? patch(r) : r).toList(),
    ));
    notify(ToastKind.success, l10n?.resourceUpdatedToast ?? 'Resource updated');
  }

  void deleteResource(String id) {
    final r = _data.resources
        .where((x) => x.id == id)
        .cast<UserResource?>()
        .firstWhere((x) => true, orElse: () => null);
    _setData(_data.copyWith(
        resources: _data.resources.where((x) => x.id != id).toList()));
    if (r != null) {
      try {
        final file = dart_io.File(r.imagePath);
        if (file.existsSync()) file.deleteSync();
      } catch (_) {}
      notify(ToastKind.info, l10n?.itemRemovedToast(r.title) ?? '"${r.title}" removed');
    }
  }

  /* ---- Settings ---- */
  void addCustomCategory(CustomCategory cat) {
    final list = [..._data.settings.customCategories, cat];
    updateSettings((s) => s.copyWith(customCategories: list));
  }

  void deleteCustomCategory(String id) {
    final list =
        _data.settings.customCategories.where((c) => c.id != id).toList();
    updateSettings((s) => s.copyWith(customCategories: list));
  }

  void updateSettings(UserSettings Function(UserSettings) patch) {
    final prev = _data.settings;
    final next = patch(prev);
    _setData(_data.copyWith(settings: next));
    // Only resync when something reminder-relevant actually changed —
    // toggling the theme or time format shouldn't touch notifications.
    if (prev.taskRemindersEnabled != next.taskRemindersEnabled ||
        prev.habitRemindersEnabled != next.habitRemindersEnabled ||
        prev.dailyPlanningRemindersEnabled !=
            next.dailyPlanningRemindersEnabled ||
        prev.dailyPlanningMorningHour != next.dailyPlanningMorningHour ||
        prev.dailyPlanningEveningHour != next.dailyPlanningEveningHour) {
      resyncAllReminders();
    }
  }

  /// NOTIFICATIONS SYSTEM: re-applies every task/habit/daily-planning
  /// reminder from scratch, based on the store's current data and
  /// settings. Called once after app startup (see splash_screen.dart) —
  /// this is what makes reminders self-heal after a device reboot, since
  /// AlarmManager-based alarms don't survive one on their own (see
  /// NotificationService's own doc comment for the full reasoning behind
  /// that trade-off) — and again whenever a reminder-related setting
  /// changes (see updateSettings above), so turning a toggle on
  /// retroactively schedules every already-existing eligible task/habit,
  /// not just ones created afterward.
  void resyncAllReminders() {
    if (_data.settings.taskRemindersEnabled) {
      for (final t in _data.tasks) {
        NotificationService.scheduleTaskReminder(t);
      }
    } else {
      for (final t in _data.tasks) {
        NotificationService.cancelTaskReminder(t.id);
      }
    }
    if (_data.settings.habitRemindersEnabled) {
      for (final h in _data.habits) {
        NotificationService.scheduleHabitReminder(h);
      }
    } else {
      for (final h in _data.habits) {
        NotificationService.cancelHabitReminder(h.id);
      }
    }
    // Self-contained: checks dailyPlanningRemindersEnabled itself and
    // cancels if off, so no if/else needed here.
    NotificationService.scheduleDailyPlanningReminders(_data.settings);
  }

  /* ---- Reviews ---- */
  void saveReview(String key, DailyReview review) {
    _setData(_data.copyWith(reviews: {..._data.reviews, key: review}));
    notify(ToastKind.success, l10n?.reflectionSavedToast ?? 'Reflection saved');
  }

  /* ---- Data management ---- */
  // BUG FIX (audit report #1): restoring a backup used to be a raw data
  // swap with zero notification bookkeeping. Two separate problems from
  // that: any reminder already scheduled with the OS for a task/habit id
  // that doesn't exist in the *restored* data kept sitting there
  // uncancelled — stale, pointing at content that's now gone — and any
  // task/habit in the restored data that has a reminder enabled would
  // NOT actually get one scheduled with the OS, since only the
  // create/update paths above ever call scheduleTaskReminder /
  // scheduleHabitReminder; a raw `_setData(next)` bypasses all of that
  // silently. Cancelling every reminder tied to the *old* data before
  // the swap, then calling the same `resyncAllReminders()` the app
  // already uses after startup and after a reminder-relevant settings
  // change, closes both gaps with logic that's already trusted elsewhere
  // rather than new, one-off code.
  void replaceAllData(MeridianData next) {
    for (final t in _data.tasks) {
      NotificationService.cancelTaskReminder(t.id);
    }
    for (final h in _data.habits) {
      NotificationService.cancelHabitReminder(h.id);
    }
    _setData(next);
    resyncAllReminders();
  }

  void resetAllData() {
    for (final r in _data.resources) {
      try {
        final file = dart_io.File(r.imagePath);
        if (file.existsSync()) file.deleteSync();
      } catch (_) {}
    }
    // BUG FIX: this used to reset settings back to UserSettings.defaults()
    // too — silently wiping the person's name, language, pomodoro
    // durations, every notification toggle, and their blocked-apps list,
    // none of which the confirmation dialog ("This permanently deletes
    // every task, habit, focus session, and review...") ever mentioned.
    // Preserve settings; only the content the dialog actually describes
    // gets cleared.
    //
    // Also cancel every scheduled task/habit reminder explicitly first —
    // deleteTask/deleteHabit already do this one at a time, but this
    // path replaces the whole data set directly without going through
    // either of them, so without this loop any already-scheduled
    // reminder would keep firing later for a task or habit that no
    // longer exists.
    for (final t in _data.tasks) {
      NotificationService.cancelTaskReminder(t.id);
    }
    for (final h in _data.habits) {
      NotificationService.cancelHabitReminder(h.id);
    }
    _setData(createEmptyData().copyWith(settings: _data.settings));
    notify(ToastKind.info, l10n?.allDataResetToast ?? 'All local data has been reset');
  }

  void loadDemoData(MeridianData demo) {
    _setData(demo);
    notify(ToastKind.success, l10n?.exampleDataLoadedToast ?? 'Example data loaded');
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _toastTimer?.cancel();
    toastListenable.dispose();
    super.dispose();
  }
}
