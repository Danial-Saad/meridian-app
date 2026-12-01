import 'dart:convert';
import 'package:flutter/foundation.dart' show compute, visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/domain.dart';
import '../utils/format_utils.dart';

// PERF FIX (audit): compute() was already being used here, but its own
// justifying comments overstated what it actually offloaded. Passing
// `jsonEncode` (or `jsonDecode`) alone to compute() only moves that one
// function's own work to a background isolate — building the *argument*
// you hand it still happens first, on the calling (UI) isolate, before
// compute() ever gets involved. `compute(jsonEncode, data.toJson())`
// therefore ran `data.toJson()` — a full recursive walk over every task,
// habit, resource, focus-log entry, and review, each building its own
// nested Map — entirely on the UI thread; only the final Map-to-String
// step actually moved. Symmetrically, `compute(jsonDecode, raw)` moved
// the string-to-Map parse, but `_migrateData` and `_dataFromJson`
// (which rebuild every one of those same objects from the decoded Map)
// still ran on the UI isolate afterward. For "hundreds of tasks/focus
// sessions" — the exact scenario the original comments cite — that left
// roughly half of the intended fix not actually happening.
//
// Fixed by giving compute() top-level functions that take the *input*
// (a MeridianData object to encode; a decoded Map to migrate+parse) and
// do the *entire* chain of work — object-graph walk and all — inside the
// background isolate, returning only the final, already-fully-processed
// result (a String to save; a MeridianData to hand back to the store).
// MeridianData and everything nested inside it (Task, Habit, UserResource,
// UserSettings, FocusLogEntry, DailyReview, and the enums they use) are
// plain data classes with no Timer/Stream/platform-channel state, so
// they're safe to send across the isolate boundary compute() uses.
String _encodeMeridianData(MeridianData data) => jsonEncode(data.toJson());

MeridianData _migrateAndParse(Map<String, dynamic> parsed) {
  final migrated = _migrateData(parsed);
  return _dataFromJson(migrated);
}

@visibleForTesting
Map<String, dynamic> migrateDataForTesting(Map<String, dynamic> data) =>
    _migrateData(data);

@visibleForTesting
MeridianData migrateAndParseForTesting(Map<String, dynamic> parsed) =>
    _migrateAndParse(parsed);

const String _storageKey = 'meridian-data';
const int kMeridianDataVersion = 3; // --- FEATURE 2: رفعنا الإصدار إلى 3 ---

MeridianData createEmptyData() => MeridianData(
      version: kMeridianDataVersion,
      tasks: const [],
      habits: const [],
      resources: const [],
      settings: UserSettings.defaults(),
      focusLog: const [],
      reviews: const {},
    );

Map<String, dynamic> _migrateData(Map<String, dynamic> data) {
  final version =
      (data['version'] is num) ? (data['version'] as num).toInt() : 0;

  if (version < 1) {
    final today = dayKey(DateTime.now());
    final rawTasks = (data['tasks'] as List?) ?? [];
    data = {
      ...data,
      'version': 1,
      'tasks': rawTasks.map((t) {
        final m = Map<String, dynamic>.from(t as Map);
        if (m['taskDate'] is! String) m['taskDate'] = today;
        return m;
      }).toList(),
    };
  }

  if (version < 2) {
    data = {
      ...data,
      'version': 2,
      'resources': [],
    };
  }

  // --- FEATURE 2: Data Migration لحماية المهام القديمة ---
  if (version < 3) {
    final rawTasks = (data['tasks'] as List?) ?? [];
    data = {
      ...data,
      'version': 3,
      'tasks': rawTasks.map((t) {
        final m = Map<String, dynamic>.from(t as Map);
        m['postponedCount'] = m['postponedCount'] ?? 0;
        return m;
      }).toList(),
    };
  }

  return data;
}

bool _isPlausibleMeridianData(dynamic value) {
  if (value is! Map) return false;
  return value['tasks'] is List &&
      value['habits'] is List &&
      value['settings'] is Map &&
      value['focusLog'] is List &&
      value['reviews'] is Map;
}

MeridianData _dataFromJson(Map<String, dynamic> json) {
  final today = dayKey(DateTime.now());
  final tasks = ((json['tasks'] as List?) ?? [])
      .map((t) => Task.fromJson(Map<String, dynamic>.from(t as Map),
          fallbackDate: today))
      .toList();
  final habits = ((json['habits'] as List?) ?? [])
      .map((h) => Habit.fromJson(Map<String, dynamic>.from(h as Map)))
      .toList();
  final resources = ((json['resources'] as List?) ?? [])
      .map((r) => UserResource.fromJson(Map<String, dynamic>.from(r as Map)))
      .toList();
  final settings = json['settings'] is Map
      ? UserSettings.fromJson(
          Map<String, dynamic>.from(json['settings'] as Map))
      : UserSettings.defaults();
  final focusLog = ((json['focusLog'] as List?) ?? [])
      .map((f) => FocusLogEntry.fromJson(Map<String, dynamic>.from(f as Map)))
      .toList();
  final rawReviews = (json['reviews'] as Map?) ?? {};
  final reviews = <String, DailyReview>{
    for (final e in rawReviews.entries)
      e.key.toString():
          DailyReview.fromJson(Map<String, dynamic>.from(e.value as Map)),
  };
  final recurrences = ((json['recurrences'] as List?) ?? [])
      .whereType<Map>()
      .map((r) => Recurrence.tryFromJson(Map<String, dynamic>.from(r)))
      .whereType<Recurrence>()
      .toList();
  return MeridianData(
    version: kMeridianDataVersion,
    tasks: tasks,
    habits: habits,
    resources: resources,
    settings: settings,
    focusLog: focusLog,
    reviews: reviews,
    recurrences: recurrences,
  );
}

class LoadResult {
  final MeridianData data;
  final bool isFresh;
  final bool recoveredFromCorruption;

  const LoadResult(
      {required this.data,
      required this.isFresh,
      required this.recoveredFromCorruption});
}

Future<LoadResult> loadData() async {
  SharedPreferences prefs;
  try {
    prefs = await SharedPreferences.getInstance();
  } catch (_) {
    return LoadResult(
        data: createEmptyData(), isFresh: true, recoveredFromCorruption: false);
  }

  final raw = prefs.getString(_storageKey);
  if (raw == null) {
    return LoadResult(
        data: createEmptyData(), isFresh: true, recoveredFromCorruption: false);
  }

  dynamic parsed;
  try {
    // Decode happens on the calling isolate here — deliberately: what
    // needs to move to the background is the *migration + object
    // construction* below (the expensive, O(total data) part), and
    // compute() can only take one top-level function. Decode is cheap
    // relative to that (a single native JSON parse, not a Dart-level
    // walk rebuilding N objects), so it stays inline; see
    // _migrateAndParse below for where the actual heavy lifting moves.
    parsed = jsonDecode(raw);
  } catch (_) {
    return LoadResult(
        data: createEmptyData(), isFresh: false, recoveredFromCorruption: true);
  }

  if (!_isPlausibleMeridianData(parsed)) {
    return LoadResult(
        data: createEmptyData(), isFresh: false, recoveredFromCorruption: true);
  }

  try {
    // PERF FIX (audit): _migrateData + _dataFromJson together walk every
    // task/habit/resource/focusLog/review in the saved data, rebuilding
    // each as a full Dart object — exactly the "cost grows with total
    // data ever saved" work this function's docs already flagged for
    // jsonDecode alone. Both now run inside compute()'s background
    // isolate via _migrateAndParse, not just the decode step.
    final data =
        await compute(_migrateAndParse, Map<String, dynamic>.from(parsed as Map));
    return LoadResult(
        data: data, isFresh: false, recoveredFromCorruption: false);
  } catch (_) {
    return LoadResult(
        data: createEmptyData(), isFresh: false, recoveredFromCorruption: true);
  }
}

Future<bool> saveData(MeridianData data) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    // PERF FIX (audit): see _encodeMeridianData's doc comment above —
    // data.toJson() (the expensive, size-of-all-data-ever-saved part)
    // now runs inside compute()'s background isolate together with
    // jsonEncode, instead of toJson() running on the UI isolate first
    // and only the encode step being offloaded.
    final encoded = await compute(_encodeMeridianData, data);
    final ok = await prefs.setString(_storageKey, encoded);
    return ok;
  } catch (_) {
    return false;
  }
}

Future<void> clearData() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
  } catch (_) {}
}
