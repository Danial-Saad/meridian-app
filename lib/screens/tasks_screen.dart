import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../l10n/app_localizations.dart';
import '../models/domain.dart';
import '../store/meridian_store.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import '../utils/link_utils.dart';
import '../widgets/shared/buttons.dart';
import '../widgets/shared/confirm_dialog.dart';
import '../widgets/shared/empty_state.dart';
import '../widgets/shared/field_label.dart';
import '../widgets/shared/mrd_bidi_text_field.dart';
import '../widgets/shared/mrd_checkbox.dart';
import '../widgets/shared/tab_scope.dart';
import '../widgets/tasks/custom_category_modal.dart';
import '../widgets/tasks/task_modal.dart';

enum _StatusFilter { all, open, completed, skipped }
enum _DateFilter { all, today, upcoming, past }

/// Ported from TasksScreen.tsx, including its date-scope filter (today's
/// list is no longer implicitly "all tasks" once tasks carry a real date).
class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  _StatusFilter _filter = _StatusFilter.all;
  String? _catFilter; // null = all, 'enum:<name>', or 'custom:<id>'
  _DateFilter _dateFilter = _DateFilter.today;
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeController = context.watch<ThemeController>();
    final c = themeController.colors;
    final isPink = themeController.appThemeMode == AppThemeMode.pinkPurple;
    final taskMascot = isPink
        ? 'assets/illustrations/mascot_tasks_luna_clipboard.webp'
        : 'assets/illustrations/mascot_tasks_alex.webp';
    final store = watchActiveStore(context);
    final tasks = store.tasks;
    final settings = store.settings;
    final todayKey = dayKey(DateTime.now());
    final l10n = AppLocalizations.of(context)!;

    var filtered = tasks.where((t) {
      switch (_filter) {
        case _StatusFilter.all:
          return true;
        case _StatusFilter.completed:
          return t.status == TaskStatus.completed;
        case _StatusFilter.skipped:
          return t.status == TaskStatus.skipped;
        case _StatusFilter.open:
          return t.status != TaskStatus.completed && t.status != TaskStatus.skipped;
      }
    }).where((t) {
      if (_catFilter == null) return true;
      if (_catFilter!.startsWith('custom:')) {
        return t.customCategoryId == _catFilter!.substring(7);
      }
      if (_catFilter!.startsWith('enum:')) {
        return t.customCategoryId == null &&
            t.category.name == _catFilter!.substring(5);
      }
      return true;
    }).where((t) {
      switch (_dateFilter) {
        case _DateFilter.all:
          return true;
        case _DateFilter.today:
          return t.taskDate == todayKey;
        case _DateFilter.upcoming:
          return t.taskDate.compareTo(todayKey) > 0;
        case _DateFilter.past:
          return t.taskDate.compareTo(todayKey) < 0;
      }
    }).toList()
      ..sort((a, b) => a.taskDate == b.taskDate ? a.start.compareTo(b.start) : a.taskDate.compareTo(b.taskDate));

    final query = _searchCtrl.text.trim().toLowerCase();
    if (query.isNotEmpty) {
      filtered = filtered.where((t) => t.title.toLowerCase().contains(query)).toList();
    }

    final skippedCount = tasks.where((t) => t.status == TaskStatus.skipped).length;
    final completedCount = tasks.where((t) => t.status == TaskStatus.completed).length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openCreate(context, store, todayKey, settings),
        backgroundColor: c.primary,
        foregroundColor: c.primaryInk,
        child: const Icon(Icons.add),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
        children: [
          Text(l10n.tasksTitle, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: c.text)),
          const SizedBox(height: 4),
          Text(l10n.tasksSummary(tasks.length, completedCount), style: TextStyle(fontSize: 13, color: c.textDim)),
          const SizedBox(height: 12),
          MrdBidiTextField(
            controller: _searchCtrl,
            style: TextStyle(color: c.text, fontSize: 13.5),
            decoration: mrdInputDecoration(c, hint: l10n.searchTasksHint).copyWith(
              prefixIcon: Icon(Icons.search, size: 18, color: c.textFaint),
              suffixIcon: _searchCtrl.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: l10n.clearSearchTooltip,
                      icon: Icon(Icons.close, size: 16, color: c.textFaint),
                      onPressed: () => setState(() => _searchCtrl.clear()),
                    ),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                MrdPill(
                  active: _dateFilter == _DateFilter.today,
                  onTap: () => setState(() => _dateFilter = _DateFilter.today),
                  label: l10n.todayWord,
                ),
                const SizedBox(width: 8),
                MrdPill(
                  active: _dateFilter == _DateFilter.upcoming,
                  onTap: () => setState(() => _dateFilter = _DateFilter.upcoming),
                  label: l10n.upcomingFilter,
                ),
                const SizedBox(width: 8),
                MrdPill(
                  active: _dateFilter == _DateFilter.past,
                  onTap: () => setState(() => _dateFilter = _DateFilter.past),
                  label: l10n.pastFilter,
                ),
                const SizedBox(width: 8),
                MrdPill(
                  active: _dateFilter == _DateFilter.all,
                  onTap: () => setState(() => _dateFilter = _DateFilter.all),
                  label: l10n.anyDateFilter,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                MrdPill(
                  active: _filter == _StatusFilter.all,
                  onTap: () => setState(() => _filter = _StatusFilter.all),
                  label: l10n.allFilter,
                ),
                const SizedBox(width: 8),
                MrdPill(
                  active: _filter == _StatusFilter.open,
                  onTap: () => setState(() => _filter = _StatusFilter.open),
                  label: l10n.openFilter,
                ),
                const SizedBox(width: 8),
                MrdPill(
                  active: _filter == _StatusFilter.completed,
                  onTap: () => setState(() => _filter = _StatusFilter.completed),
                  label: l10n.statusCompleted,
                ),
                if (skippedCount > 0) ...[
                  const SizedBox(width: 8),
                  MrdPill(
                    active: _filter == _StatusFilter.skipped,
                    onTap: () => setState(() => _filter = _StatusFilter.skipped),
                    label: l10n.statusSkipped,
                  ),
                ],
                const SizedBox(width: 8),
                Container(
                  width: 1,
                  height: 18,
                  margin: const EdgeInsets.symmetric(vertical: 7),
                  color: c.border,
                ),
                const SizedBox(width: 8),
                _buildCategoryFilterButton(context, c, settings, tasks),
              ],
            ),
          ),
          const SizedBox(height: 18),
          if (tasks.isEmpty)
            EmptyState(
              title: l10n.tasksEmptyTitle,
              subtitle: l10n.tasksEmptySubtitle,
              actionLabel: l10n.createTaskButton,
              onAction: () => _openCreate(context, store, todayKey, settings),
              icon: Icons.checklist,
              // Mascot with a ticked-off checklist (Alex for classic, Luna for pink).
              illustration: taskMascot,
              // Pink Luna is a tall full-body pose, so she gets a bit more height.
              illustrationHeight: isPink ? 280 : 230,
            )
          else if (filtered.isEmpty)
            EmptyState(title: l10n.tasksNoMatchTitle, subtitle: l10n.tasksNoMatchSubtitle, icon: Icons.filter_alt_outlined, illustration: 'assets/illustrations/empty_search.svg')
          else
            ...filtered.map((t) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _TaskRow(
                    task: t,
                    settings: settings,
                    todayKey: todayKey,
                    onEdit: () => _openEdit(context, store, t, settings),
                    onToggle: () => store.toggleTaskComplete(t.id),
                    onDelete: () => showMrdConfirm(
                      context,
                      title: l10n.taskDeleteTitle,
                      description: l10n.taskDeleteDesc(t.title),
                      confirmLabel: l10n.deleteLabel,
                      onConfirm: () => store.deleteTask(t.id),
                    ),
                  ),
                )),
        ],
      ),
    );
  }

  Widget _buildCategoryFilterButton(
    BuildContext context,
    MeridianColors c,
    UserSettings settings,
    List<Task> tasks,
  ) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    String label = isAr ? 'الفئات' : 'Categories';
    Color? dotColor;
    String? emoji;
    IconData? icon = Icons.filter_list_rounded;
    final isActive = _catFilter != null;

    if (_catFilter != null) {
      if (_catFilter!.startsWith('custom:')) {
        final id = _catFilter!.substring(7);
        final custom = settings.customCategories.firstWhere(
          (cc) => cc.id == id,
          orElse: () =>
              const CustomCategory(id: '', name: '', colorHex: '#2196F3', emoji: '🏷️'),
        );
        if (custom.id.isNotEmpty) {
          label = custom.name;
          emoji = custom.emoji;
          dotColor = hexToColor(custom.colorHex);
          icon = null;
        }
      } else if (_catFilter!.startsWith('enum:')) {
        final cat = taskCategoryFromString(_catFilter!.substring(5));
        final info = kCategories[cat]!;
        label = categoryLabel(context, cat);
        dotColor = info.color;
        icon = info.icon;
      }
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openCategoryFilterSheet(context, c, tasks, settings),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isActive ? (dotColor ?? c.primaryText) : c.border,
              width: isActive ? 1.5 : 1.0,
            ),
            color: isActive
                ? (dotColor ?? c.primary).withValues(alpha: 0.12)
                : Colors.transparent,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (emoji != null) ...[
                Text(emoji, style: const TextStyle(fontSize: 13)),
                const SizedBox(width: 5),
              ] else if (icon != null) ...[
                Icon(icon,
                    size: 14,
                    color: isActive ? (dotColor ?? c.primaryText) : c.textDim),
                const SizedBox(width: 5),
              ] else if (dotColor != null) ...[
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                  color: isActive ? (dotColor ?? c.primaryText) : c.textDim,
                ),
              ),
              const SizedBox(width: 4),
              if (isActive)
                GestureDetector(
                  onTap: () => setState(() => _catFilter = null),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(Icons.close,
                        size: 13, color: dotColor ?? c.primaryText),
                  ),
                )
              else
                Icon(Icons.keyboard_arrow_down_rounded,
                    size: 16, color: c.textDim),
            ],
          ),
        ),
      ),
    );
  }

  void _openCategoryFilterSheet(
    BuildContext context,
    MeridianColors c,
    List<Task> tasks,
    UserSettings settings,
  ) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final l10n = AppLocalizations.of(context)!;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: c.bgElevated,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            border: Border.all(color: c.border),
          ),
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.7,
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: c.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isAr ? 'تصفية حسب الفئة' : 'Filter by Category',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: c.text,
                        ),
                      ),
                      if (_catFilter != null)
                        TextButton(
                          onPressed: () {
                            setState(() => _catFilter = null);
                            Navigator.of(ctx).pop();
                          },
                          child: Text(
                            isAr ? 'إلغاء التصفية' : 'Clear',
                            style: TextStyle(color: c.primary, fontSize: 13),
                          ),
                        ),
                    ],
                  ),
                ),
                Divider(height: 1, color: c.border),
                Flexible(
                  child: ListView(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    children: [
                      _categoryOptionTile(
                        ctx: ctx,
                        c: c,
                        title: l10n.allCategoriesFilter,
                        count: tasks.length,
                        isSelected: _catFilter == null,
                        leading:
                            Icon(Icons.apps_rounded, size: 18, color: c.textDim),
                        onTap: () {
                          setState(() => _catFilter = null);
                          Navigator.of(ctx).pop();
                        },
                      ),
                      const SizedBox(height: 4),
                      ...kCategories.entries.map((e) {
                        final catTasksCount = tasks
                            .where((t) =>
                                t.customCategoryId == null &&
                                t.category == e.key)
                            .length;
                        return _categoryOptionTile(
                          ctx: ctx,
                          c: c,
                          title: categoryLabel(context, e.key),
                          count: catTasksCount,
                          isSelected: _catFilter == 'enum:${e.key.name}',
                          leading:
                              Icon(e.value.icon, size: 18, color: e.value.color),
                          onTap: () {
                            setState(() => _catFilter = 'enum:${e.key.name}');
                            Navigator.of(ctx).pop();
                          },
                        );
                      }),
                      if (settings.customCategories.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 4),
                          child: Text(
                            isAr ? 'فئاتك المخصصة' : 'Custom Categories',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: c.textFaint,
                            ),
                          ),
                        ),
                        ...settings.customCategories.map((cc) {
                          final count = tasks
                              .where((t) => t.customCategoryId == cc.id)
                              .length;
                          return _categoryOptionTile(
                            ctx: ctx,
                            c: c,
                            title: cc.name,
                            count: count,
                            isSelected: _catFilter == 'custom:${cc.id}',
                            leading: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(cc.emoji,
                                    style: const TextStyle(fontSize: 16)),
                                const SizedBox(width: 6),
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: hexToColor(cc.colorHex),
                                  ),
                                ),
                              ],
                            ),
                            onTap: () {
                              setState(() => _catFilter = 'custom:${cc.id}');
                              Navigator.of(ctx).pop();
                            },
                          );
                        }),
                      ],
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: () async {
                          Navigator.of(ctx).pop();
                          final newCat = await showCustomCategoryModal(context);
                          if (newCat != null && mounted) {
                            setState(() => _catFilter = 'custom:${newCat.id}');
                          }
                        },
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 12),
                          child: Row(
                            children: [
                              Icon(Icons.add_circle_outline,
                                  size: 18, color: c.primary),
                              const SizedBox(width: 10),
                              Text(
                                isAr
                                    ? 'إضافة فئة جديدة...'
                                    : 'Add new category...',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: c.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _categoryOptionTile({
    required BuildContext ctx,
    required MeridianColors c,
    required String title,
    required int count,
    required bool isSelected,
    required Widget leading,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: isSelected ? c.primaryBg : Colors.transparent,
        ),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                  color: isSelected ? c.primaryText : c.text,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: isSelected
                    ? c.primaryText.withValues(alpha: 0.15)
                    : c.surface,
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: isSelected ? c.primaryText : c.textDim,
                ),
              ),
            ),
            if (isSelected) ...[
              const SizedBox(width: 8),
              Icon(Icons.check, size: 16, color: c.primaryText),
            ],
          ],
        ),
      ),
    );
  }

  void _openCreate(BuildContext context, MeridianStore store, String todayKey, UserSettings settings) {
    showTaskModal(
      context,
      mode: 'create',
      presetDate: todayKey,
      timeFormat24: settings.timeFormat24,
      onSave: store.addTask,
    );
  }

  void _openEdit(BuildContext context, MeridianStore store, Task task, UserSettings settings) {
    showTaskModal(
      context,
      mode: 'edit',
      task: task,
      presetDate: task.taskDate,
      timeFormat24: settings.timeFormat24,
      onSave: (data) => store.updateTask(task.id, (current) => current.copyWith(
            title: data.title,
            category: data.category,
            customCategoryId: data.customCategoryId,
            priority: data.priority,
            status: data.status,
            start: data.start,
            duration: data.duration,
            notes: data.notes,
            taskDate: data.taskDate,
            link: data.link,
            subtasks: data.subtasks,
          )),
      onDelete: () {
        Navigator.of(context).pop();
        final l10n = AppLocalizations.of(context)!;
        showMrdConfirm(
          context,
          title: l10n.taskDeleteTitle,
          description: l10n.taskDeleteDesc(task.title),
          confirmLabel: l10n.deleteLabel,
          onConfirm: () => store.deleteTask(task.id),
        );
      },
    );
  }
}

String? _dateBadgeLabel(String taskDate, String todayKey, AppLocalizations l10n) {
  if (taskDate == todayKey) return null;
  final d = parseDayKey(taskDate);
  return fmtDateShort(d, l10n);
}

class _TaskRow extends StatelessWidget {
  final Task task;
  final UserSettings settings;
  final String todayKey;
  final VoidCallback onEdit;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  const _TaskRow({
    required this.task,
    required this.settings,
    required this.todayKey,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final l10n = AppLocalizations.of(context)!;
    final cat = resolveCategoryInfo(
      task,
      customCategories: settings.customCategories,
      context: context,
    );
    final pri = kPriorities[task.priority]!;
    final completed = task.status == TaskStatus.completed;
    final skipped = task.status == TaskStatus.skipped;
    final inProgress = task.status == TaskStatus.inProgress;
    final dateBadge = _dateBadgeLabel(task.taskDate, todayKey, l10n);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(border: Border.all(color: c.border), borderRadius: BorderRadius.circular(12), color: c.surface),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          MrdCheckbox(checked: completed, onTap: onToggle, size: 19),
          const SizedBox(width: 12),
          Expanded(
            child: InkWell(
              onTap: onEdit,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      decoration: completed ? TextDecoration.lineThrough : null,
                      fontStyle: skipped ? FontStyle.italic : FontStyle.normal,
                      color: completed || skipped ? c.textFaint : c.text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      Text(
                        '${dateBadge != null ? '$dateBadge · ' : ''}${minutesToLabel(task.start, l10n, settings.timeFormat24)} · ${task.duration}m',
                        style: TextStyle(fontSize: 11, color: dateBadge != null ? c.primaryText : c.textFaint, fontFamily: 'monospace'),
                      ),
                      _badge(cat.emoji != null ? '${cat.emoji} ${cat.label}' : cat.label, cat.color),
                      _badge(priorityLabel(context, task.priority), pri.color),
                      if (inProgress)
                        _badge(l10n.statusInProgress, c.primaryText),
                      if (task.subtasks.isNotEmpty)
                        _badge('✓ ${task.subtasks.where((x) => x.done).length}/${task.subtasks.length}', c.primaryText),
                      if (task.seriesId != null)
                        _badge('↻', c.primaryText),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (task.link != null && task.link!.trim().isNotEmpty) ...[
            MrdIconOnlyButton(onTap: () => openTaskLink(context, task.link!, l10n), icon: Icons.open_in_new, label: l10n.openLinkLabel, size: 14),
            const SizedBox(width: 8), // UI FIX (audit report #8): see MrdIconOnlyButton's own comment — keeps expanded tap targets from overlapping.
          ],
          MrdIconOnlyButton(onTap: onEdit, icon: Icons.edit_outlined, label: l10n.editLabel, size: 14),
          const SizedBox(width: 8),
          MrdIconOnlyButton(onTap: onDelete, icon: Icons.delete_outline, label: l10n.deleteLabel, size: 14, danger: true),
        ],
      ),
    );
  }

  Widget _badge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color)),
    );
  }
}
