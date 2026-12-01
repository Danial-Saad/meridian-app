/// Domain types for Meridian's local-first data model.
library;

enum TaskCategory { study, work, personal, health, project }

/// فئة مخصصة يُنشئها المستخدم — مُخزَّنة في UserSettings.customCategories
/// ومرتبطة بالمهمة عبر Task.customCategoryId.
class CustomCategory {
  final String id;
  final String name;
  final String colorHex; // مثل '#FF5733'
  final String emoji;    // مثل '🎮'

  const CustomCategory({
    required this.id,
    required this.name,
    required this.colorHex,
    required this.emoji,
  });

  CustomCategory copyWith({String? name, String? colorHex, String? emoji}) =>
      CustomCategory(
        id: id,
        name: name ?? this.name,
        colorHex: colorHex ?? this.colorHex,
        emoji: emoji ?? this.emoji,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'colorHex': colorHex,
        'emoji': emoji,
      };

  factory CustomCategory.fromJson(Map<String, dynamic> json) => CustomCategory(
        id: (json['id'] as String?) ?? '',
        name: (json['name'] as String?) ?? '',
        colorHex: (json['colorHex'] as String?) ?? '#2196F3',
        emoji: (json['emoji'] as String?) ?? '🏷️',
      );
}

enum TaskPriority { low, medium, high, urgent }

enum TaskStatus { todo, inProgress, completed, skipped }

TaskCategory taskCategoryFromString(String s) => TaskCategory.values.firstWhere(
      (e) => e.name == s,
      orElse: () => TaskCategory.study,
    );

TaskPriority taskPriorityFromString(String s) => TaskPriority.values.firstWhere(
      (e) => e.name == s,
      orElse: () => TaskPriority.medium,
    );

String taskStatusToWire(TaskStatus s) {
  switch (s) {
    case TaskStatus.todo:
      return 'todo';
    case TaskStatus.inProgress:
      return 'in_progress';
    case TaskStatus.completed:
      return 'completed';
    case TaskStatus.skipped:
      return 'skipped';
  }
}

TaskStatus taskStatusFromWire(String s) {
  switch (s) {
    case 'in_progress':
      return TaskStatus.inProgress;
    case 'completed':
      return TaskStatus.completed;
    case 'skipped':
      return TaskStatus.skipped;
    default:
      return TaskStatus.todo;
  }
}

/// One checklist step inside a [Task]. Optional everywhere: tasks saved
/// before this existed simply have none, so no data migration is needed.
class Subtask {
  final String id;
  final String title;
  final bool done;

  const Subtask({required this.id, required this.title, this.done = false});

  Subtask copyWith({String? title, bool? done}) =>
      Subtask(id: id, title: title ?? this.title, done: done ?? this.done);

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'done': done};

  factory Subtask.fromJson(Map<String, dynamic> json) => Subtask(
        id: (json['id'] as String?) ?? '',
        title: (json['title'] as String?) ?? '',
        done: json['done'] == true,
      );
}

class Task {
  final String id;
  final String title;
  final TaskCategory category;
  final TaskPriority priority;
  final TaskStatus status;
  final int start;
  final int duration;
  final String notes;
  final String taskDate;
  final String? link;
  final int postponedCount;
  // FEATURE (Analytics Feature 2 — "no delay amount" was a documented
  // gap: `postponedCount` says *how many times* a task was pushed back,
  // but nothing recorded *by how much*. Set once, the first time a task
  // is ever postponed (see `updateTask` in meridian_store.dart) — left
  // untouched on any later postponement, so it always holds the true
  // original date rather than the most recent "previous" one, and the
  // gap between this and the current `taskDate` is the *total* delay
  // accumulated across every reschedule, not just the latest move. Null
  // for a task that's never been postponed, including all pre-existing
  // tasks/backups from before this field existed (see `fromJson` below).
  final String? originalDate;
  final List<Subtask> subtasks;
  // Set on every instance of a repeating task; links it to its Recurrence.
  final String? seriesId;
  // إذا كانت غير null، تشير إلى CustomCategory في UserSettings بدلاً من category enum
  final String? customCategoryId;

  const Task({
    required this.id,
    required this.title,
    required this.category,
    required this.priority,
    required this.status,
    required this.start,
    required this.duration,
    required this.notes,
    required this.taskDate,
    this.link,
    this.postponedCount = 0,
    this.originalDate,
    this.subtasks = const [],
    this.seriesId,
    this.customCategoryId,
  });

  Task copyWith({
    String? title,
    TaskCategory? category,
    TaskPriority? priority,
    TaskStatus? status,
    int? start,
    int? duration,
    String? notes,
    String? taskDate,
    Object? link = _unset,
    int? postponedCount,
    Object? originalDate = _unset,
    List<Subtask>? subtasks,
    Object? seriesId = _unset,
    Object? customCategoryId = _unset,
  }) {
    return Task(
      id: id,
      title: title ?? this.title,
      category: category ?? this.category,
      priority: priority ?? this.priority,
      status: status ?? this.status,
      start: start ?? this.start,
      duration: duration ?? this.duration,
      notes: notes ?? this.notes,
      taskDate: taskDate ?? this.taskDate,
      link: identical(link, _unset) ? this.link : link as String?,
      postponedCount: postponedCount ?? this.postponedCount,
      originalDate: identical(originalDate, _unset)
          ? this.originalDate
          : originalDate as String?,
      subtasks: subtasks ?? this.subtasks,
      seriesId: identical(seriesId, _unset) ? this.seriesId : seriesId as String?,
      customCategoryId: identical(customCategoryId, _unset)
          ? this.customCategoryId
          : customCategoryId as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'category': category.name,
        'priority': priority.name,
        'status': taskStatusToWire(status),
        'start': start,
        'duration': duration,
        'notes': notes,
        'taskDate': taskDate,
        if (link != null) 'link': link,
        'postponedCount': postponedCount,
        if (originalDate != null) 'originalDate': originalDate,
        if (subtasks.isNotEmpty)
          'subtasks': subtasks.map((x) => x.toJson()).toList(),
        if (seriesId != null) 'seriesId': seriesId,
        if (customCategoryId != null) 'customCategoryId': customCategoryId,
      };

  factory Task.fromJson(Map<String, dynamic> json, {String? fallbackDate}) {
    return Task(
      id: json['id'] as String,
      title: (json['title'] as String?) ?? '',
      category:
          taskCategoryFromString((json['category'] as String?) ?? 'study'),
      priority:
          taskPriorityFromString((json['priority'] as String?) ?? 'medium'),
      status: taskStatusFromWire((json['status'] as String?) ?? 'todo'),
      start: (json['start'] as num?)?.toInt() ?? 0,
      duration: (json['duration'] as num?)?.toInt() ?? 30,
      notes: (json['notes'] as String?) ?? '',
      taskDate: (json['taskDate'] as String?) ?? fallbackDate ?? '',
      link: json['link'] as String?,
      postponedCount: (json['postponedCount'] as num?)?.toInt() ?? 0,
      // Absent on any task saved before this field existed — null is
      // exactly right for those, not a fallback needing a real value:
      // "never postponed" is unknowable for old data, and treating it as
      // "not postponed" (rather than guessing a date) is the honest
      // default.
      originalDate: json['originalDate'] as String?,
      subtasks: (json['subtasks'] is List)
          ? (json['subtasks'] as List)
              .whereType<Map>()
              .map((m) => Subtask.fromJson(Map<String, dynamic>.from(m)))
              .where((x) => x.id.isNotEmpty && x.title.trim().isNotEmpty)
              .toList()
          : const [],
      seriesId: json['seriesId'] as String?,
      customCategoryId: json['customCategoryId'] as String?,
    );
  }
}

class NewTask {
  final String title;
  final TaskCategory category;
  final TaskPriority priority;
  final TaskStatus status;
  final int start;
  final int duration;
  final String notes;
  final String taskDate;
  final String? link;
  final List<Subtask> subtasks;
  // null = does not repeat; otherwise one of kRepeatRules.
  final String? repeat;
  // إذا كانت غير null، تشير إلى CustomCategory بدلاً من category enum
  final String? customCategoryId;

  const NewTask({
    required this.title,
    required this.category,
    required this.priority,
    required this.status,
    required this.start,
    required this.duration,
    required this.notes,
    required this.taskDate,
    this.link,
    this.subtasks = const [],
    this.repeat,
    this.customCategoryId,
  });
}

/// True for a string hexToColor (constants.dart) can actually parse:
/// '#RRGGBB' or '#AARRGGBB', with or without the leading '#'. Used at
/// load time so a corrupted or hand-edited color value is caught once,
/// here, rather than crashing later wherever it happens to be rendered.
final RegExp _hexColorRe = RegExp(r'^#?([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$');
String _validHexOrDefault(String? raw) =>
    (raw != null && _hexColorRe.hasMatch(raw)) ? raw : '#2196F3';

class Habit {
  final String id;
  final String name;
  final String emoji;
  final String color;
  final Map<String, bool> logs;
  final String? reminderTime;
  // Day-key ("YYYY-MM-DD") the habit was created on. Used so the 30-day
  // completion-rate stat divides by how long the habit has actually
  // existed rather than always by 30 — without this, a brand-new habit
  // completed perfectly for its first 3 days showed "10%" (3/30) instead
  // of the honest 100%, which reads as a failing habit right out of the
  // gate. Legacy habits saved before this field existed get a backfilled
  // date safely more than 30 days in the past (see
  // _fallbackOldHabitCreatedDate below) so their behavior doesn't change.
  final String createdDate;
  // Lets someone stop tracking a habit temporarily (a seasonal habit, a
  // planned break) without deleting it and losing its history — the only
  // option before this field existed. A paused habit is skipped by the
  // Dashboard's "what's left to do today" list and stops sending
  // reminders regardless of the per-habit reminder time or the global
  // Settings toggle, but its logs, streak, and completion-rate history
  // are untouched and still visible on the Habits screen.
  final bool paused;
  // Optional duration goal ("keep this habit for 90 days"), chosen in the
  // habit modal: the first day of the goal as a day-key ("YYYY-MM-DD") and
  // its length in days (1..365). Both are set together or both are null —
  // there is no goal. Optional on purpose, exactly like `reminderTime`: a
  // habit saved before these fields existed simply reads as "no goal", so no
  // data migration and no change to the data version. The goal never touches
  // `createdDate` or `logs`, so a habit's percentages and streaks are the
  // same with or without one. See habitGoalProgress (store/habit_math.dart).
  final String? goalStart;
  final int? goalDays;

  const Habit({
    required this.id,
    required this.name,
    required this.emoji,
    required this.color,
    required this.logs,
    this.reminderTime,
    required this.createdDate,
    this.paused = false,
    this.goalStart,
    this.goalDays,
  });

  Habit copyWith(
      {String? name,
      String? emoji,
      String? color,
      Map<String, bool>? logs,
      Object? reminderTime = _unset,
      String? createdDate,
      bool? paused,
      Object? goalStart = _unset,
      Object? goalDays = _unset}) {
    return Habit(
      id: id,
      name: name ?? this.name,
      emoji: emoji ?? this.emoji,
      color: color ?? this.color,
      logs: logs ?? this.logs,
      reminderTime: identical(reminderTime, _unset)
          ? this.reminderTime
          : reminderTime as String?,
      createdDate: createdDate ?? this.createdDate,
      paused: paused ?? this.paused,
      goalStart: identical(goalStart, _unset)
          ? this.goalStart
          : goalStart as String?,
      goalDays:
          identical(goalDays, _unset) ? this.goalDays : goalDays as int?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'emoji': emoji,
        'color': color,
        'target': 'daily',
        'logs': {for (final k in logs.keys) k: true},
        if (reminderTime != null) 'reminderTime': reminderTime,
        'createdDate': createdDate,
        'paused': paused,
        if (goalStart != null && goalDays != null) 'goalStart': goalStart,
        if (goalStart != null && goalDays != null) 'goalDays': goalDays,
      };

  factory Habit.fromJson(Map<String, dynamic> json) {
    final rawLogs = (json['logs'] as Map?) ?? {};
    // The goal is all-or-nothing and read defensively (a hand-edited or
    // damaged backup must not crash the load): anything that isn't a
    // "YYYY-MM-DD" start plus a whole number of days in 1..365 means
    // "no goal" rather than a half-valid one.
    final rawGoalStart = json['goalStart'];
    final rawGoalDays = json['goalDays'];
    String? goalStart = rawGoalStart is String ? rawGoalStart : null;
    int? goalDays = rawGoalDays is num ? rawGoalDays.toInt() : null;
    if (goalStart == null ||
        !_goalDayKeyRe.hasMatch(goalStart) ||
        goalDays == null ||
        goalDays < 1 ||
        goalDays > 365) {
      goalStart = null;
      goalDays = null;
    }
    return Habit(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? '',
      emoji: (json['emoji'] as String?) ?? '🎯',
      // BUG FIX (audit): only an *absent* color fell back to the default
      // before — a present-but-invalid one (corrupt data, a hand-edited
      // or damaged backup file; see backup.dart, which validates JSON
      // shape but not individual field values) passed straight through
      // and later crashed hexToColor's int.parse the first time this
      // habit's color was rendered (e.g. opening it for edit). Validating
      // the hex pattern here means bad data is caught once, at load
      // time, rather than repeatedly at every render site — the same
      // reasoning already applied to every other field in this factory.
      color: _validHexOrDefault(json['color'] as String?),
      logs: {for (final k in rawLogs.keys) k.toString(): true},
      reminderTime: json['reminderTime'] as String?,
      createdDate:
          (json['createdDate'] as String?) ?? _fallbackOldHabitCreatedDate(),
      paused: (json['paused'] as bool?) ?? false,
      goalStart: goalStart,
      goalDays: goalDays,
    );
  }
}

/// A "YYYY-MM-DD" day-key, as written by dayKey() in format_utils.dart.
final RegExp _goalDayKeyRe = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// Backfill for habits saved before `createdDate` existed. 45 days back is
/// a safe margin past the 30-day completion-rate window, so a habit that
/// falls back to this date computes the exact same completion rate it
/// always has — this only changes behavior for habits created after this
/// field was added.
String _fallbackOldHabitCreatedDate() {
  final n = DateTime.now();
  final d = DateTime(n.year, n.month, n.day - 45); // calendar days, not 45*24h
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

class NewHabit {
  final String name;
  final String emoji;
  final String color;
  final String? reminderTime;
  final String createdDate;
  // Optional duration goal; set together or both null (see Habit.goalStart).
  // Unlike `createdDate`, which editing ignores, these are applied on both
  // add and edit — null on an edit removes an existing goal.
  final String? goalStart;
  final int? goalDays;
  const NewHabit(
      {required this.name,
      required this.emoji,
      required this.color,
      this.reminderTime,
      required this.createdDate,
      this.goalStart,
      this.goalDays});
}

class HabitWithStats {
  final Habit habit;
  final int streak;
  final int best;
  final int completionRate;
  final List<bool> last30;
  final List<bool> last7;
  // FEATURE (Analytics Feature 3 — "weekly-vs-monthly breakdown" and a
  // "missed-days count", the two gaps this card was missing): both
  // windows are age-aware the same way `completionRate` already is —
  // a habit created 3 days ago is judged against a 3-day window, not
  // artificially penalized against a 7- or 30-day one it couldn't
  // possibly have filled yet. Raw counts are exposed (not just a
  // percentage) so the UI can show "missed X of Y days" honestly
  // instead of back-computing an approximation from a rounded rate.
  final int weeklyRate;
  final int weeklyCompletedDays;
  final int weeklyWindowDays;
  final int monthlyCompletedDays;
  final int monthlyWindowDays;

  const HabitWithStats({
    required this.habit,
    required this.streak,
    required this.best,
    required this.completionRate,
    required this.last30,
    required this.last7,
    required this.weeklyRate,
    required this.weeklyCompletedDays,
    required this.weeklyWindowDays,
    required this.monthlyCompletedDays,
    required this.monthlyWindowDays,
  });

  String get id => habit.id;
  String get name => habit.name;
  String get emoji => habit.emoji;
  String get color => habit.color;
  bool get paused => habit.paused;
  Map<String, bool> get logs => habit.logs;
  int get missedThisWeek => weeklyWindowDays - weeklyCompletedDays;
  int get missedThisMonth => monthlyWindowDays - monthlyCompletedDays;
}

class FocusLogEntry {
  final String? taskId;
  final int minutes;
  final int at;

  const FocusLogEntry(
      {required this.taskId, required this.minutes, required this.at});

  Map<String, dynamic> toJson() =>
      {'taskId': taskId, 'minutes': minutes, 'at': at};

  factory FocusLogEntry.fromJson(Map<String, dynamic> json) => FocusLogEntry(
        taskId: json['taskId'] as String?,
        minutes: (json['minutes'] as num?)?.toInt() ?? 0,
        at: (json['at'] as num?)?.toInt() ?? 0,
      );
}

class DailyReview {
  final int tasksCompleted;
  final int tasksTotal;
  final int focusMinutes;
  final int habitsCompleted;
  final int habitsTotal;
  final String wentWell;
  final String improve;
  final int savedAt;

  const DailyReview({
    required this.tasksCompleted,
    required this.tasksTotal,
    required this.focusMinutes,
    required this.habitsCompleted,
    required this.habitsTotal,
    required this.wentWell,
    required this.improve,
    required this.savedAt,
  });

  Map<String, dynamic> toJson() => {
        'tasksCompleted': tasksCompleted,
        'tasksTotal': tasksTotal,
        'focusMinutes': focusMinutes,
        'habitsCompleted': habitsCompleted,
        'habitsTotal': habitsTotal,
        'wentWell': wentWell,
        'improve': improve,
        'savedAt': savedAt,
      };

  factory DailyReview.fromJson(Map<String, dynamic> json) => DailyReview(
        tasksCompleted: (json['tasksCompleted'] as num?)?.toInt() ?? 0,
        tasksTotal: (json['tasksTotal'] as num?)?.toInt() ?? 0,
        focusMinutes: (json['focusMinutes'] as num?)?.toInt() ?? 0,
        habitsCompleted: (json['habitsCompleted'] as num?)?.toInt() ?? 0,
        habitsTotal: (json['habitsTotal'] as num?)?.toInt() ?? 0,
        wentWell: (json['wentWell'] as String?) ?? '',
        improve: (json['improve'] as String?) ?? '',
        savedAt: (json['savedAt'] as num?)?.toInt() ?? 0,
      );
}

/// Default loudness of the Focus ambient sound (slider position, 0..1).
const double kAmbientDefaultVolume = 0.6;

/// Slider value from storage or from a backup: anything odd becomes the default.
double clampAmbientVolume(Object? raw) {
  if (raw is! num || raw.isNaN) return kAmbientDefaultVolume;
  final v = raw.toDouble();
  return v < 0 ? 0.0 : (v > 1 ? 1.0 : v);
}

String? _nonEmptyString(Object? raw) =>
    (raw is String && raw.trim().isNotEmpty) ? raw : null;

/// How many songs the user can keep for Focus mode. Every song is a private
/// copy inside the app, so the list is capped to keep the app's storage sane.
const int kAmbientMaxTracks = 15;

/// One song the user added for Focus mode. The audio is a file inside the
/// app's private "ambient" folder; only its name, the title shown in the list,
/// the point where it starts playing and its size (to spot the same song being
/// added twice) are stored here.
class AmbientTrack {
  const AmbientTrack({
    required this.fileName,
    required this.title,
    this.startMs = 0,
    this.bytes = 0,
  });

  /// Name of the copy inside the app's ambient folder (a plain file name).
  final String fileName;

  /// What the list shows ("Rain on the roof").
  final String title;

  /// Where playback starts (and where it jumps back to when the song repeats).
  final int startMs;

  /// Size of the stored file; 0 when unknown (songs saved by older versions).
  final int bytes;

  Duration get start => Duration(milliseconds: startMs);

  AmbientTrack copyWith({String? title, int? startMs}) => AmbientTrack(
        fileName: fileName,
        title: title ?? this.title,
        startMs: startMs ?? this.startMs,
        bytes: bytes,
      );

  Map<String, dynamic> toJson() => {
        'fileName': fileName,
        'title': title,
        if (startMs > 0) 'startMs': startMs,
        if (bytes > 0) 'bytes': bytes,
      };

  /// Null for anything that is not a usable entry (a hand-edited backup, say):
  /// the name must be a plain file name so it can never point outside the folder.
  static AmbientTrack? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = _nonEmptyString(raw['fileName']);
    if (name == null || name.contains('/') || name.contains('\\')) return null;
    final startRaw = raw['startMs'];
    final bytesRaw = raw['bytes'];
    final start = startRaw is num && startRaw.isFinite ? startRaw.toInt() : 0;
    final bytes = bytesRaw is num && bytesRaw.isFinite ? bytesRaw.toInt() : 0;
    return AmbientTrack(
      fileName: name,
      title: _nonEmptyString(raw['title']) ?? name,
      startMs: start < 0 ? 0 : start,
      bytes: bytes < 0 ? 0 : bytes,
    );
  }
}

/// Reads the saved songs. A settings file from before the list existed holds
/// at most one song (`ambientCustomFile`): it becomes the first entry, so
/// nothing the user already added is lost.
List<AmbientTrack> _parseAmbientLibrary(Map<String, dynamic> json) {
  final out = <AmbientTrack>[];
  final seen = <String>{};
  final raw = json['ambientLibrary'];
  if (raw is List) {
    for (final entry in raw) {
      final track = AmbientTrack.fromJson(entry);
      if (track != null && seen.add(track.fileName)) out.add(track);
    }
  }
  final legacy = _nonEmptyString(json['ambientCustomFile']);
  if (legacy != null && !legacy.contains('/') && !legacy.contains('\\') && seen.add(legacy)) {
    out.add(AmbientTrack(
      fileName: legacy,
      title: _nonEmptyString(json['ambientCustomName']) ?? legacy,
    ));
  }
  return out.length > kAmbientMaxTracks ? out.sublist(0, kAmbientMaxTracks) : out;
}

class UserSettings {
  final int pomodoroFocus;
  final int pomodoroBreak;
  final bool timeFormat24;
  final int weekStart;
  final bool notificationsEnabled;
  final bool taskRemindersEnabled;
  final bool habitRemindersEnabled;
  final bool dailyPlanningRemindersEnabled;
  final int dailyPlanningMorningHour;
  final int dailyPlanningEveningHour;

  // لغة التطبيق
  final String? languageCode;

  // اسم المستخدم (اختياري) — يُستخدم للترحيب الشخصي بالشاشة الرئيسية
  final String? userName;

  // هل أغلق المستخدم بانر "أضف اسمك" بالشاشة الرئيسية (يبقى مخفي دائمًا بعدها)
  final bool nameBannerDismissed;

  // قائمة التطبيقات المحظورة
  final List<String> blockedApps;

  // قائمة الفئات المخصصة التي أنشأها المستخدم
  final List<CustomCategory> customCategories;

  // Focus ambient sound. `ambientSound` is a built-in sound id, 'custom' (the
  // user's own song) or null (off). The song itself is a file inside the app's
  // storage; only its file name and display title are kept here, so a backup
  // restored on another device simply finds the file missing.
  final String? ambientSound;
  final double ambientVolume;
  final String? ambientCustomFile;
  final String? ambientCustomName;

  /// Every song the user added (newest first). `ambientCustomFile` points at
  /// the one that is selected.
  final List<AmbientTrack> ambientLibrary;

  const UserSettings({
    required this.pomodoroFocus,
    required this.pomodoroBreak,
    required this.timeFormat24,
    required this.weekStart,
    required this.notificationsEnabled,
    required this.taskRemindersEnabled,
    required this.habitRemindersEnabled,
    required this.dailyPlanningRemindersEnabled,
    required this.dailyPlanningMorningHour,
    required this.dailyPlanningEveningHour,
    this.languageCode,
    this.userName,
    this.nameBannerDismissed = false,
    this.blockedApps = const [],
    this.customCategories = const [],
    this.ambientSound,
    this.ambientVolume = kAmbientDefaultVolume,
    this.ambientCustomFile,
    this.ambientCustomName,
    this.ambientLibrary = const [],
  });

  UserSettings copyWith({
    int? pomodoroFocus,
    int? pomodoroBreak,
    bool? timeFormat24,
    int? weekStart,
    bool? notificationsEnabled,
    bool? taskRemindersEnabled,
    bool? habitRemindersEnabled,
    bool? dailyPlanningRemindersEnabled,
    int? dailyPlanningMorningHour,
    int? dailyPlanningEveningHour,
    Object? languageCode = _unset,
    Object? userName = _unset,
    bool? nameBannerDismissed,
    List<String>? blockedApps,
    List<CustomCategory>? customCategories,
    Object? ambientSound = _unset,
    double? ambientVolume,
    Object? ambientCustomFile = _unset,
    Object? ambientCustomName = _unset,
    List<AmbientTrack>? ambientLibrary,
  }) {
    return UserSettings(
      pomodoroFocus: pomodoroFocus ?? this.pomodoroFocus,
      pomodoroBreak: pomodoroBreak ?? this.pomodoroBreak,
      timeFormat24: timeFormat24 ?? this.timeFormat24,
      weekStart: weekStart ?? this.weekStart,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      taskRemindersEnabled: taskRemindersEnabled ?? this.taskRemindersEnabled,
      habitRemindersEnabled:
          habitRemindersEnabled ?? this.habitRemindersEnabled,
      dailyPlanningRemindersEnabled:
          dailyPlanningRemindersEnabled ?? this.dailyPlanningRemindersEnabled,
      dailyPlanningMorningHour:
          dailyPlanningMorningHour ?? this.dailyPlanningMorningHour,
      dailyPlanningEveningHour:
          dailyPlanningEveningHour ?? this.dailyPlanningEveningHour,
      languageCode: identical(languageCode, _unset)
          ? this.languageCode
          : languageCode as String?,
      userName: identical(userName, _unset)
          ? this.userName
          : userName as String?,
      nameBannerDismissed: nameBannerDismissed ?? this.nameBannerDismissed,
      blockedApps: blockedApps ?? this.blockedApps,
      customCategories: customCategories ?? this.customCategories,
      ambientSound: identical(ambientSound, _unset)
          ? this.ambientSound
          : ambientSound as String?,
      ambientVolume: ambientVolume ?? this.ambientVolume,
      ambientCustomFile: identical(ambientCustomFile, _unset)
          ? this.ambientCustomFile
          : ambientCustomFile as String?,
      ambientCustomName: identical(ambientCustomName, _unset)
          ? this.ambientCustomName
          : ambientCustomName as String?,
      ambientLibrary: ambientLibrary ?? this.ambientLibrary,
    );
  }

  Map<String, dynamic> toJson() => {
        'pomodoroFocus': pomodoroFocus,
        'pomodoroBreak': pomodoroBreak,
        'timeFormat24': timeFormat24,
        'weekStart': weekStart,
        'notificationsEnabled': notificationsEnabled,
        'taskRemindersEnabled': taskRemindersEnabled,
        'habitRemindersEnabled': habitRemindersEnabled,
        'dailyPlanningRemindersEnabled': dailyPlanningRemindersEnabled,
        'dailyPlanningMorningHour': dailyPlanningMorningHour,
        'dailyPlanningEveningHour': dailyPlanningEveningHour,
        if (languageCode != null) 'languageCode': languageCode,
        if (userName != null && userName!.trim().isNotEmpty)
          'userName': userName,
        'nameBannerDismissed': nameBannerDismissed,
        'blockedApps': blockedApps,
        'customCategories': customCategories.map((c) => c.toJson()).toList(),
        if (ambientSound != null) 'ambientSound': ambientSound,
        'ambientVolume': ambientVolume,
        if (ambientCustomFile != null) 'ambientCustomFile': ambientCustomFile,
        if (ambientCustomName != null) 'ambientCustomName': ambientCustomName,
        if (ambientLibrary.isNotEmpty)
          'ambientLibrary': ambientLibrary.map((t) => t.toJson()).toList(),
      };

  factory UserSettings.fromJson(Map<String, dynamic> json) => UserSettings(
        pomodoroFocus: (json['pomodoroFocus'] as num?)?.toInt() ?? 25,
        pomodoroBreak: (json['pomodoroBreak'] as num?)?.toInt() ?? 5,
        timeFormat24: (json['timeFormat24'] as bool?) ?? false,
        weekStart: (json['weekStart'] as num?)?.toInt() ?? 1,
        notificationsEnabled: (json['notificationsEnabled'] as bool?) ?? true,
        taskRemindersEnabled: (json['taskRemindersEnabled'] as bool?) ?? false,
        habitRemindersEnabled:
            (json['habitRemindersEnabled'] as bool?) ?? false,
        dailyPlanningRemindersEnabled:
            (json['dailyPlanningRemindersEnabled'] as bool?) ?? false,
        dailyPlanningMorningHour:
            (json['dailyPlanningMorningHour'] as num?)?.toInt() ?? 8,
        dailyPlanningEveningHour:
            (json['dailyPlanningEveningHour'] as num?)?.toInt() ?? 20,
        languageCode: json['languageCode'] as String?,
        userName: json['userName'] as String?,
        nameBannerDismissed: (json['nameBannerDismissed'] as bool?) ?? false,
        blockedApps: (json['blockedApps'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            [],
        customCategories: (json['customCategories'] as List<dynamic>?)
                ?.whereType<Map>()
                .map((e) => CustomCategory.fromJson(Map<String, dynamic>.from(e)))
                .where((c) => c.id.isNotEmpty && c.name.trim().isNotEmpty)
                .toList() ??
            const [],
        ambientSound: _nonEmptyString(json['ambientSound']),
        ambientVolume: clampAmbientVolume(json['ambientVolume']),
        ambientCustomFile: _nonEmptyString(json['ambientCustomFile']),
        ambientCustomName: _nonEmptyString(json['ambientCustomName']),
        ambientLibrary: _parseAmbientLibrary(json),
      );

  static UserSettings defaults() => const UserSettings(
      pomodoroFocus: 25,
      pomodoroBreak: 5,
      timeFormat24: false,
      weekStart: 1,
      notificationsEnabled: true,
      taskRemindersEnabled: false,
      habitRemindersEnabled: false,
      dailyPlanningRemindersEnabled: false,
      dailyPlanningMorningHour: 8,
      dailyPlanningEveningHour: 20,
      languageCode: null,
      userName: null,
      nameBannerDismissed: false,
      blockedApps: [],
      customCategories: []);
}

class DayStats {
  final int completed;
  final int total;
  final int skipped;
  final int actionable;
  final int pct;
  final int focusMinutes;
  final Task? nextTask;
  final int productivityScore;

  const DayStats({
    required this.completed,
    required this.total,
    required this.skipped,
    required this.actionable,
    required this.pct,
    required this.focusMinutes,
    required this.nextTask,
    required this.productivityScore,
  });

  /// Alias for [total] — use this in tests and UI code that benefits from
  /// the more descriptive name; the stored field stays `total` so existing
  /// serialisation and production callers are unaffected.
  int get totalTasks => total;

  static DayStats empty() => const DayStats(
        completed: 0,
        total: 0,
        skipped: 0,
        actionable: 0,
        pct: 0,
        focusMinutes: 0,
        nextTask: null,
        productivityScore: 0,
      );
}

class HistoryDay {
  final String date;
  final int totalTasks;
  final int completed;
  final int skipped;
  final int focusMinutes;

  const HistoryDay({
    required this.date,
    required this.totalTasks,
    required this.completed,
    required this.skipped,
    required this.focusMinutes,
  });
}

enum ToastKind { success, info, error }

class ToastState {
  final ToastKind kind;
  final String text;
  final String key;
  const ToastState({required this.kind, required this.text, required this.key});
}

class UserResource {
  final String id;
  final String title;
  final String? description;
  final String imagePath;
  final String url;
  final int createdAt;

  const UserResource({
    required this.id,
    required this.title,
    this.description,
    required this.imagePath,
    required this.url,
    required this.createdAt,
  });

  UserResource copyWith({
    String? title,
    String? description,
    String? imagePath,
    String? url,
  }) {
    return UserResource(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      imagePath: imagePath ?? this.imagePath,
      url: url ?? this.url,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'imagePath': imagePath,
        'url': url,
        'createdAt': createdAt,
      };

  factory UserResource.fromJson(Map<String, dynamic> json) => UserResource(
        id: json['id'] as String,
        title: (json['title'] as String?) ?? 'Untitled',
        description: json['description'] as String?,
        imagePath: (json['imagePath'] as String?) ?? '',
        url: (json['url'] as String?) ?? '',
        createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      );
}

/// Allowed values for [Recurrence.rule] / [NewTask.repeat].
const List<String> kRepeatRules = ['daily', 'weekdays', 'weekly'];

/// A repeating-task rule. Instances are normal [Task]s (see
/// store/recurrence.dart); this only remembers the rule, the template to
/// copy, and how far instances have been generated.
class Recurrence {
  final String id;
  final String rule;
  final String startDate;
  final String? endDate;
  final String generatedThrough;
  final Task template;

  const Recurrence({
    required this.id,
    required this.rule,
    required this.startDate,
    this.endDate,
    required this.generatedThrough,
    required this.template,
  });

  Recurrence copyWith({String? generatedThrough}) => Recurrence(
        id: id,
        rule: rule,
        startDate: startDate,
        endDate: endDate,
        generatedThrough: generatedThrough ?? this.generatedThrough,
        template: template,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'rule': rule,
        'startDate': startDate,
        if (endDate != null) 'endDate': endDate,
        'generatedThrough': generatedThrough,
        'template': template.toJson(),
      };

  /// Returns null for anything malformed, so one bad entry can never make
  /// the whole data file unreadable.
  static Recurrence? tryFromJson(Map<String, dynamic> json) {
    try {
      final id = json['id'] as String?;
      final rule = json['rule'] as String?;
      final start = json['startDate'] as String?;
      final tpl = json['template'];
      if (id == null || id.isEmpty || start == null || tpl is! Map) return null;
      if (rule == null || !kRepeatRules.contains(rule)) return null;
      return Recurrence(
        id: id,
        rule: rule,
        startDate: start,
        endDate: json['endDate'] as String?,
        generatedThrough: (json['generatedThrough'] as String?) ?? start,
        template: Task.fromJson(Map<String, dynamic>.from(tpl),
            fallbackDate: start),
      );
    } catch (_) {
      return null;
    }
  }
}

class MeridianData {
  final int version;
  final List<Task> tasks;
  final List<Habit> habits;
  final List<UserResource> resources;
  final UserSettings settings;
  final List<FocusLogEntry> focusLog;
  final Map<String, DailyReview> reviews;
  final List<Recurrence> recurrences;

  const MeridianData({
    required this.version,
    required this.tasks,
    required this.habits,
    required this.resources,
    required this.settings,
    required this.focusLog,
    required this.reviews,
    this.recurrences = const [],
  });

  MeridianData copyWith({
    List<Task>? tasks,
    List<Habit>? habits,
    List<UserResource>? resources,
    UserSettings? settings,
    List<FocusLogEntry>? focusLog,
    Map<String, DailyReview>? reviews,
    List<Recurrence>? recurrences,
  }) {
    return MeridianData(
      version: version,
      tasks: tasks ?? this.tasks,
      habits: habits ?? this.habits,
      resources: resources ?? this.resources,
      settings: settings ?? this.settings,
      focusLog: focusLog ?? this.focusLog,
      reviews: reviews ?? this.reviews,
      recurrences: recurrences ?? this.recurrences,
    );
  }

  Map<String, dynamic> toJson() => {
        'version': version,
        'tasks': tasks.map((t) => t.toJson()).toList(),
        'habits': habits.map((h) => h.toJson()).toList(),
        'resources': resources.map((r) => r.toJson()).toList(),
        'settings': settings.toJson(),
        'focusLog': focusLog.map((f) => f.toJson()).toList(),
        'reviews': {for (final e in reviews.entries) e.key: e.value.toJson()},
        if (recurrences.isNotEmpty)
          'recurrences': recurrences.map((r) => r.toJson()).toList(),
      };
}

const Object _unset = Object();
