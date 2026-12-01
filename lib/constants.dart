import 'package:flutter/material.dart';
import 'l10n/app_localizations.dart';
import 'models/domain.dart';

class CategoryInfo {
  final String label;
  final Color color;
  // Redundant with `color` on purpose — task blocks on the Planner grid
  // are color-coded by category with no text label (not enough room),
  // so relying on color alone to tell categories apart isn't usable for
  // colorblind users. A distinct icon per category is a second,
  // shape-based cue that works even if the colors themselves don't read
  // as different.
  final IconData icon;
  final String? emoji;
  const CategoryInfo(this.label, this.color, this.icon, {this.emoji});
}

class PriorityInfo {
  final String label;
  final Color color;
  const PriorityInfo(this.label, this.color);
}

/// Category colors, ported verbatim from constants.ts (which itself is
/// ported verbatim from the approved prototype's tokens). Deliberately
/// distinct from the accent blue so tasks stay visually distinguishable
/// from brand chrome on the Planner and Day Ring.
const Map<TaskCategory, CategoryInfo> kCategories = {
  TaskCategory.study:
      CategoryInfo('Study', Color(0xFF8B5CF6), Icons.school_outlined),
  TaskCategory.work:
      CategoryInfo('Work', Color(0xFF0EA5A4), Icons.work_outline),
  TaskCategory.personal:
      CategoryInfo('Personal', Color(0xFF4ADE80), Icons.person_outline),
  TaskCategory.health:
      CategoryInfo('Health', Color(0xFFF5A623), Icons.favorite_outline),
  TaskCategory.project:
      CategoryInfo('Project', Color(0xFFF0596A), Icons.rocket_launch_outlined),
};

const Map<TaskPriority, PriorityInfo> kPriorities = {
  TaskPriority.low: PriorityInfo('Low', Color(0xFF57576D)),
  TaskPriority.medium: PriorityInfo('Medium', Color(0xFF0EA5A4)),
  TaskPriority.high: PriorityInfo('High', Color(0xFFF5A623)),
  TaskPriority.urgent: PriorityInfo('Urgent', Color(0xFFF0596A)),
};

class TaskStatusOption {
  final TaskStatus id;
  final String label;
  const TaskStatusOption(this.id, this.label);
}

const kTaskStatuses = [
  TaskStatusOption(TaskStatus.todo, 'To do'),
  TaskStatusOption(TaskStatus.inProgress, 'In progress'),
  TaskStatusOption(TaskStatus.completed, 'Completed'),
  TaskStatusOption(TaskStatus.skipped, 'Skipped'),
];

const kHabitEmojis = [
  '💪',
  '📚',
  '💧',
  '📖',
  '🧘',
  '🏃',
  '🎯',
  '🎨',
  '🛌',
  '🥗',
  '✍️',
  '🎸'
];
const kHabitColors = [
  Color(0xFF2196F3),
  Color(0xFF0D47A1),
  Color(0xFF4ADE80),
  Color(0xFFF5A623),
  Color(0xFFF0596A),
  Color(0xFF8B5CF6),
];

const kCategoryColors = [
  Color(0xFF8B5CF6),
  Color(0xFF0EA5A4),
  Color(0xFF4ADE80),
  Color(0xFFF5A623),
  Color(0xFFF0596A),
  Color(0xFF3B82F6),
  Color(0xFFEC4899),
  Color(0xFF10B981),
  Color(0xFF6366F1),
  Color(0xFFF97316),
];

const kCategoryEmojis = [
  '🏷️', '📚', '💼', '💡', '🎯', '🚀', '🎨', '💻', '🏋️', '❤️',
  '🍳', '🛒', '✈️', '🎵', '🌿', '☕', '🔬', '🏠', '🎬', '⭐',
];

CategoryInfo resolveCategoryInfo(
  Task task, {
  List<CustomCategory> customCategories = const [],
  BuildContext? context,
}) {
  if (task.customCategoryId != null && task.customCategoryId!.isNotEmpty) {
    for (final c in customCategories) {
      if (c.id == task.customCategoryId) {
        return CategoryInfo(
          c.name,
          hexToColor(c.colorHex),
          Icons.label_outline,
          emoji: c.emoji,
        );
      }
    }
  }
  final base = kCategories[task.category] ?? kCategories[TaskCategory.study]!;
  final label = context != null ? categoryLabel(context, task.category) : base.label;
  return CategoryInfo(label, base.color, base.icon);
}

/// Localized display label for a task category. `kCategories[cat]!.color`
/// still supplies the color; use this instead of `.label` anywhere the
/// label is shown to the user.
String categoryLabel(BuildContext context, TaskCategory cat) {
  final l10n = AppLocalizations.of(context)!;
  switch (cat) {
    case TaskCategory.study:
      return l10n.categoryStudy;
    case TaskCategory.work:
      return l10n.categoryWork;
    case TaskCategory.personal:
      return l10n.categoryPersonal;
    case TaskCategory.health:
      return l10n.categoryHealth;
    case TaskCategory.project:
      return l10n.categoryProject;
  }
}

/// Localized display label for a task priority. `kPriorities[pri]!.color`
/// still supplies the color; use this instead of `.label` anywhere the
/// label is shown to the user.
String priorityLabel(BuildContext context, TaskPriority pri) {
  final l10n = AppLocalizations.of(context)!;
  switch (pri) {
    case TaskPriority.low:
      return l10n.priorityLow;
    case TaskPriority.medium:
      return l10n.priorityMedium;
    case TaskPriority.high:
      return l10n.priorityHigh;
    case TaskPriority.urgent:
      return l10n.priorityUrgent;
  }
}

/// Localized display label for a task status — use instead of
/// `kTaskStatuses`' `.label` anywhere the label is shown to the user.
String taskStatusLabel(BuildContext context, TaskStatus status) {
  final l10n = AppLocalizations.of(context)!;
  switch (status) {
    case TaskStatus.todo:
      return l10n.statusTodo;
    case TaskStatus.inProgress:
      return l10n.statusInProgress;
    case TaskStatus.completed:
      return l10n.statusCompleted;
    case TaskStatus.skipped:
      return l10n.statusSkipped;
  }
}

String colorToHex(Color c) =>
    '#${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

// BUG FIX (audit: crash on opening a habit with a corrupted color
// value). Habit.fromJson only supplies its '#2196F3' fallback when the
// `color` field is entirely *absent* (`json['color'] as String? ?? ...`)
// — a value that's present but not valid hex (empty string, truncated
// data, a future migration bug, a hand-edited or corrupted backup file)
// passed the type check fine and reached here untouched. int.parse then
// threw a FormatException, and since habit_modal.dart's initState()
// calls this unconditionally before the widget even builds, simply
// opening that habit's edit screen crashed the app — reachable in
// practice through Settings' Restore Backup, which validates a
// backup's overall JSON *shape* (lib/store/backup.dart) but never
// individual field values like this one. tryParse + a safe fallback
// means a corrupted color now just falls back to the app's own default
// swatch instead of crashing, matching what an absent color already did.
Color hexToColor(String hex) {
  var h = hex.replaceFirst('#', '');
  if (h.length == 6) h = 'FF$h';
  final value = int.tryParse(h, radix: 16);
  return value != null ? Color(value) : const Color(0xFF2196F3);
}

/// The version shown in Settings -> About. Keep it equal to `version:` in
/// pubspec.yaml (x.y.z+N); test/app_version_test.dart fails when they drift.
const String kAppVersionName = '3.2.1';
const int kAppBuildNumber = 10;
