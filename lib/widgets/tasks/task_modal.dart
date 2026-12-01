import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../models/domain.dart';
import '../../store/meridian_store.dart';
import '../../theme/app_theme.dart';
import '../../theme/surfaces.dart';
import '../../utils/block_push.dart' show BlockSpan;
import '../../utils/format_utils.dart';
import '../../utils/schedule_conflicts.dart';
import '../shared/field_label.dart';
import '../shared/mrd_bidi_text_field.dart';
import '../shared/modal_focus.dart';
import 'custom_category_modal.dart';

class TaskModalResult {
  final NewTask data;
  const TaskModalResult(this.data);
}

Future<void> showTaskModal(
  BuildContext context, {
  required String mode, // 'create' | 'edit'
  Task? task,
  int? presetStart,
  required String presetDate,
  required bool timeFormat24,
  required void Function(NewTask data) onSave,
  VoidCallback? onDelete,
}) async {
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => TaskModalSheet(
      mode: mode,
      task: task,
      presetStart: presetStart,
      presetDate: presetDate,
      timeFormat24: timeFormat24,
      onSave: onSave,
      onDelete: onDelete,
    ),
  );
}

class TaskModalSheet extends StatefulWidget {
  final String mode;
  final Task? task;
  final int? presetStart;
  final String presetDate;
  final bool timeFormat24;
  final void Function(NewTask data) onSave;
  final VoidCallback? onDelete;

  const TaskModalSheet({
    super.key,
    required this.mode,
    this.task,
    this.presetStart,
    required this.presetDate,
    required this.timeFormat24,
    required this.onSave,
    this.onDelete,
  });

  @override
  State<TaskModalSheet> createState() => _TaskModalSheetState();
}

class _TaskModalSheetState extends State<TaskModalSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _linkCtrl;
  late final TextEditingController _notesCtrl;
  late final TextEditingController _durationCtrl;
  late final TextEditingController _subCtrl;
  late List<Subtask> _subtasks;
  String _repeat = 'none'; // none | daily | weekdays | weekly (create mode only)
  // BUG FIX: see requestFocusOnRouteSettled() call in
  // didChangeDependencies below for why this replaces a plain
  // `autofocus: true` on the title field.
  final FocusNode _titleFocus = FocusNode();
  bool _focusRouteListenerAttached = false;
  late TaskCategory _category;
  String? _customCategoryId;
  late TaskPriority _priority;
  late TaskStatus _status;
  late String _taskDate;
  late int _startH;
  late int _startM;
  // One message per field, shown right at that field (it used to be a single
  // message under the title, so a bad duration was reported far above the
  // field, off-screen by the time the user pressed Save at the bottom).
  String? _titleError;
  String? _durationError;
  String? _linkError;
  final FocusNode _durationFocus = FocusNode();
  final FocusNode _linkFocus = FocusNode();
  final GlobalKey _titleKey = GlobalKey();
  final GlobalKey _durationKey = GlobalKey();
  final GlobalKey _linkKey = GlobalKey();
  // Set when the chosen time runs into a task that is still going on.
  _TimeConflict? _conflict;
  bool _confirmingDelete = false;

  /// Returns current time rounded up to the nearest 15 minutes (in minutes since midnight).
  static int _defaultStartMin() {
    final now = DateTime.now();
    final total = now.hour * 60 + now.minute;
    // Round up to nearest 15-minute slot
    final rounded = ((total + 14) ~/ 15) * 15;
    // Cap at 23:45 (1425 minutes)
    return rounded.clamp(0, 23 * 60 + 45);
  }

  @override
  void initState() {
    super.initState();
    final t = widget.task;
    _titleCtrl = TextEditingController(text: t?.title ?? '');
    _linkCtrl = TextEditingController(text: t?.link ?? '');
    _notesCtrl = TextEditingController(text: t?.notes ?? '');
    _category = t?.category ?? TaskCategory.study;
    _customCategoryId = t?.customCategoryId;
    _priority = t?.priority ?? TaskPriority.medium;
    _status = t?.status ?? TaskStatus.todo;
    _taskDate = t?.taskDate ?? widget.presetDate;
    final startMin = t?.start ?? widget.presetStart ?? _defaultStartMin();
    _startH = startMin ~/ 60;
    _startM = startMin % 60;
    _durationCtrl = TextEditingController(text: (t?.duration ?? 60).toString());
    _subCtrl = TextEditingController();
    _subtasks = List.of(t?.subtasks ?? const <Subtask>[]);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_focusRouteListenerAttached) {
      _focusRouteListenerAttached = true;
      requestFocusOnRouteSettled(context, _titleFocus, mounted: () => mounted);
    }
  }

  @override
  void dispose() {
    _durationFocus.dispose();
    _linkFocus.dispose();
    _titleFocus.dispose();
    _titleCtrl.dispose();
    _linkCtrl.dispose();
    _notesCtrl.dispose();
    _durationCtrl.dispose();
    _subCtrl.dispose();
    super.dispose();
  }

  String? _normalizeLink(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (RegExp(r'^https?://', caseSensitive: false).hasMatch(trimmed)) {
      return trimmed;
    }
    return 'https://$trimmed';
  }

  void _addSubtask() {
    final text = _subCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _subtasks = [..._subtasks, Subtask(id: uid(), title: text)];
      _subCtrl.clear();
    });
  }

  /// Brings the field that needs fixing into view and puts the cursor in it.
  void _reveal(GlobalKey key, FocusNode? focus) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      focus?.requestFocus();
      final target = key.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          alignment: 0.3,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _submit() {
    final l10n = AppLocalizations.of(context)!;

    // Check everything at once, so every problem is marked in one go instead
    // of being found one Save press at a time.
    final titleBad = _titleCtrl.text.trim().isEmpty;
    final normalizedLink = _normalizeLink(_linkCtrl.text);
    var linkBad = false;
    if (normalizedLink != null) {
      final uri = Uri.tryParse(normalizedLink);
      linkBad = uri == null || !uri.hasAuthority;
    }
    final duration = int.tryParse(_durationCtrl.text.trim());
    final durationBad = duration == null || duration < 1 || duration > 24 * 60;

    if (titleBad || durationBad || linkBad) {
      setState(() {
        _titleError = titleBad ? l10n.taskGiveTitleError : null;
        _durationError = durationBad ? l10n.taskInvalidDurationError : null;
        _linkError = linkBad ? l10n.taskInvalidLinkError : null;
      });
      // Go to the first problem, in the order the fields appear.
      if (titleBad) {
        _reveal(_titleKey, _titleFocus);
      } else if (durationBad) {
        // Select the bad value so one keystroke replaces it.
        _durationCtrl.selection = TextSelection(
            baseOffset: 0, extentOffset: _durationCtrl.text.length);
        _reveal(_durationKey, _durationFocus);
      } else {
        _reveal(_linkKey, _linkFocus);
      }
      return;
    }
    // A task cannot start while another one is still going on. Only checked
    // when the time or day is new or changed, so editing the notes of an old
    // task that already overlaps something is never blocked.
    final startMin = _startMin;
    final original = widget.task;
    final timeChanged = original == null ||
        original.taskDate != _taskDate ||
        original.start != startMin ||
        original.duration != duration;
    final isHistory = _status == TaskStatus.completed ||
        _status == TaskStatus.skipped;
    if (timeChanged && !isHistory) {
      final sameDay = [
        for (final t in context.read<MeridianStore>().tasks)
          if (t.taskDate == _taskDate) t,
      ];
      final spans = [
        for (final t in sameDay)
          BlockSpan(
            id: t.id,
            start: t.start,
            duration: t.duration,
            locked: t.status == TaskStatus.completed ||
                t.status == TaskStatus.skipped,
          ),
      ];
      final inTheWay = blocksInTheWay(
          start: startMin,
          duration: duration,
          others: spans,
          ignoreId: original?.id);
      if (inTheWay.isNotEmpty) {
        final first = inTheWay.first;
        final firstTask = sameDay.firstWhere((t) => t.id == first.id);
        final range =
            '${minutesToLabel(first.start, l10n, widget.timeFormat24)} – '
            '${minutesToLabel(first.start + first.duration, l10n, widget.timeFormat24)}';
        setState(() {
          _conflict = _TimeConflict(
            message: l10n.taskOverlapError(firstTask.title, range),
            freeStart: firstFreeStart(
                from: startMin,
                duration: duration,
                others: spans,
                ignoreId: original?.id),
          );
        });
        _reveal(_durationKey, null);
        return;
      }
    }

    // Text typed in the "add a step" box but never confirmed with the +
    // button still counts, rather than being silently dropped on save.
    final pending = _subCtrl.text.trim();
    final subtasks = pending.isEmpty
        ? _subtasks
        : [..._subtasks, Subtask(id: uid(), title: pending)];
    widget.onSave(NewTask(
      title: _titleCtrl.text.trim(),
      category: _category,
      priority: _priority,
      status: _status,
      start: _startH * 60 + _startM,
      duration: duration,
      notes: _notesCtrl.text,
      taskDate: _taskDate,
      link: normalizedLink,
      subtasks: subtasks,
      repeat: (widget.mode == 'create' && _repeat != 'none') ? _repeat : null,
      customCategoryId: _customCategoryId,
    ));
    Navigator.of(context).pop();
  }

  int get _startMin => _startH * 60 + _startM;

  Future<TimeOfDay?> _askTime(TimeOfDay initial) => showTimePicker(
        context: context,
        initialTime: initial,
        // Same 12 / 24 hour choice as the rest of the app.
        builder: (ctx, child) => MediaQuery(
          data: MediaQuery.of(ctx)
              .copyWith(alwaysUse24HourFormat: widget.timeFormat24),
          child: child!,
        ),
      );

  /// Moves the start; the duration stays, so the end moves with it.
  Future<void> _pickStart() async {
    final t = await _askTime(TimeOfDay(hour: _startH, minute: _startM));
    if (t == null || !mounted) return;
    setState(() {
      _startH = t.hour;
      _startM = t.minute;
      _conflict = null;
    });
  }

  /// "From 5 to 7:15": picking the end works out the duration (an end earlier
  /// than the start means the next day: 23:00 to 01:00 is two hours).
  Future<void> _pickEnd() async {
    final l10n = AppLocalizations.of(context)!;
    final current = int.tryParse(_durationCtrl.text.trim());
    final endNow = (_startMin + ((current ?? 0) > 0 ? current! : 60)) %
        kMinutesPerDay;
    final t = await _askTime(TimeOfDay(hour: endNow ~/ 60, minute: endNow % 60));
    if (t == null || !mounted) return;
    final minutes = minutesBetween(_startMin, t.hour * 60 + t.minute);
    setState(() {
      _conflict = null;
      if (minutes == 0) {
        _durationError = l10n.taskEndSameAsStartError;
      } else {
        _durationError = null;
        _durationCtrl.text = '$minutes';
      }
    });
  }

  Future<void> _pickDate() async {
    final initial = parseDayKey(_taskDate);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(initial.year - 3),
      lastDate: DateTime(initial.year + 3),
    );
    if (picked != null) {
      setState(() {
        _taskDate = dayKey(picked);
        _conflict = null;
      });
    }
  }

  /// The message under a field that failed validation (red, with an icon;
  /// announced by screen readers when it appears).
  Widget _fieldError(MeridianColors c, String message) {
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(Icons.error_outline, size: 14, color: c.danger),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: c.dangerText, fontSize: 12, height: 1.35),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final store = context.watch<MeridianStore>();
    final customCategories = store.settings.customCategories;
    final isCustomValid = _customCategoryId != null &&
        customCategories.any((cc) => cc.id == _customCategoryId);
    final selectedCategoryKey = isCustomValid
        ? 'custom:$_customCategoryId'
        : 'enum:${_category.name}';
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final l10n = AppLocalizations.of(context)!;
    final isEdit = widget.mode == 'edit';

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: c.bgElevated,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          border: Border.all(color: c.border),
        ),
        constraints:
            BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                      color: c.border,
                      borderRadius: BorderRadius.circular(2)),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(isEdit ? l10n.editTaskModalTitle : l10n.newTaskModalTitle,
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: c.text)),
                  IconButton(
                      tooltip: l10n.closeTooltip,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.close, color: c.textDim)),
                ],
              ),
              const SizedBox(height: 8),
              FieldLabel(l10n.titleLabel, c: c),
              Column(
                key: _titleKey,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MrdBidiTextField(
                    controller: _titleCtrl,
                    focusNode: _titleFocus,
                    style: TextStyle(color: c.text, fontSize: 14),
                    decoration: mrdInputDecoration(c,
                        hint: l10n.taskTitleHint, error: _titleError != null),
                    onChanged: (_) {
                      if (_titleError != null) {
                        setState(() => _titleError = null);
                      }
                    },
                  ),
                  if (_titleError != null) _fieldError(c, _titleError!),
                ],
              ),
              const SizedBox(height: 14),
              FieldLabel(l10n.dateLabel, c: c),
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(10),
                child: InputDecorator(
                  decoration: mrdInputDecoration(c),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_taskDate,
                          style: TextStyle(color: c.text, fontSize: 13.5)),
                      Icon(Icons.calendar_today, size: 15, color: c.textFaint),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FieldLabel(l10n.categoryLabelField, c: c),
                        _Dropdown<String>(
                          c: c,
                          value: selectedCategoryKey,
                          items: [
                            ...kCategories.entries.map((e) => DropdownMenuItem<String>(
                                value: 'enum:${e.key.name}',
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Icon(e.value.icon, size: 14, color: e.value.color),
                                  const SizedBox(width: 6),
                                  Flexible(
                                      child: Text(categoryLabel(context, e.key),
                                          overflow: TextOverflow.ellipsis)),
                                ]))),
                            ...customCategories.map((cc) => DropdownMenuItem<String>(
                                value: 'custom:${cc.id}',
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Text(cc.emoji, style: const TextStyle(fontSize: 13)),
                                  const SizedBox(width: 6),
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: hexToColor(cc.colorHex),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                      child: Text(cc.name,
                                          overflow: TextOverflow.ellipsis)),
                                ]))),
                            DropdownMenuItem<String>(
                              value: '__add_custom__',
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Icon(Icons.add_circle_outline, size: 15, color: c.primary),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    isAr ? '+ فئة جديدة...' : '+ New Category...',
                                    style: TextStyle(
                                      color: c.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ]),
                            ),
                          ],
                          onChanged: (v) async {
                            if (v == null) return;
                            if (v == '__add_custom__') {
                              final newCat = await showCustomCategoryModal(context);
                              if (newCat != null && mounted) {
                                setState(() {
                                  _customCategoryId = newCat.id;
                                });
                              }
                            } else if (v.startsWith('custom:')) {
                              setState(() {
                                _customCategoryId = v.substring(7);
                              });
                            } else if (v.startsWith('enum:')) {
                              final catName = v.substring(5);
                              setState(() {
                                _customCategoryId = null;
                                _category = taskCategoryFromString(catName);
                              });
                            }
                          },
                        ),
                      ]),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FieldLabel(l10n.priorityLabelField, c: c),
                        _Dropdown<TaskPriority>(
                          c: c,
                          value: _priority,
                          items: kPriorities.entries
                              .map((e) => DropdownMenuItem(
                                  value: e.key, child: Text(priorityLabel(context, e.key))))
                              .toList(),
                          onChanged: (v) => setState(() => _priority = v!),
                        ),
                      ]),
                ),
              ]),
              if (isEdit) ...[
                const SizedBox(height: 14),
                FieldLabel(l10n.statusLabelField, c: c),
                _Dropdown<TaskStatus>(
                  c: c,
                  value: _status,
                  items: kTaskStatuses
                      .map((s) =>
                          DropdownMenuItem(value: s.id, child: Text(taskStatusLabel(context, s.id))))
                      .toList(),
                  onChanged: (v) => setState(() => _status = v!),
                ),
              ],
              const SizedBox(height: 14),
              Column(
                key: _durationKey,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              FieldLabel(l10n.taskStartLabel, c: c),
                              _TimeBox(
                                c: c,
                                text: minutesToLabel(
                                    _startMin, l10n, widget.timeFormat24),
                                error: _conflict != null,
                                onTap: _pickStart,
                              ),
                            ]),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              FieldLabel(l10n.taskEndLabel, c: c),
                              Builder(builder: (context) {
                                // 0 when empty / invalid: no end to show.
                                final dur =
                                    int.tryParse(_durationCtrl.text.trim()) ?? 0;
                                final valid = dur >= 1;
                                return _TimeBox(
                                  c: c,
                                  text: valid
                                      ? minutesToLabel(_startMin + dur,
                                          l10n, widget.timeFormat24)
                                      : '—',
                                  // "+1": it ends on the next day.
                                  badge: valid && _startMin + dur > kMinutesPerDay
                                      ? '+1'
                                      : null,
                                  error: _conflict != null,
                                  onTap: _pickEnd,
                                );
                              }),
                            ]),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FieldLabel(l10n.durationMinLabel, c: c),
                        // Numeric-only: intentionally left as a plain
                        // TextField (no bidi handling needed or wanted).
                        // Typing here moves the end time; picking the end time
                        // above fills this in.
                        TextField(
                          controller: _durationCtrl,
                          focusNode: _durationFocus,
                          keyboardType: TextInputType.number,
                          // Minutes only: no signs, no decimals (1440 max).
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(4),
                          ],
                          style: TextStyle(color: c.text, fontSize: 13.5),
                          decoration: mrdInputDecoration(c,
                              error: _durationError != null),
                          onChanged: (_) => setState(() {
                            _durationError = null;
                            _conflict = null;
                          }),
                        ),
                      ]),
                  if (_durationError != null) _fieldError(c, _durationError!),
                  if (_conflict != null)
                    Semantics(
                      liveRegion: true,
                      child: Container(
                        margin: const EdgeInsets.only(top: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: c.tint(c.danger),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: c.danger.withValues(alpha: 0.5)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 1),
                                  child: Icon(Icons.error_outline,
                                      size: 16, color: c.danger),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _conflict!.message,
                                    style: TextStyle(
                                        color: c.dangerText,
                                        fontSize: 12.5,
                                        height: 1.4),
                                  ),
                                ),
                              ],
                            ),
                            if (_conflict!.freeStart != null) ...[
                              const SizedBox(height: 8),
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    final free = _conflict!.freeStart!;
                                    setState(() {
                                      _startH = free ~/ 60;
                                      _startM = free % 60;
                                      _conflict = null;
                                    });
                                  },
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: c.primaryText,
                                    side: BorderSide(
                                        color: c.primaryText
                                            .withValues(alpha: 0.5)),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(10)),
                                  ),
                                  icon: const Icon(Icons.schedule, size: 16),
                                  label: Text(l10n.taskUseFreeSlotButton(
                                      minutesToLabel(_conflict!.freeStart!,
                                          l10n, widget.timeFormat24))),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              if (!isEdit) ...[
                FieldLabel(l10n.repeatLabel, c: c),
                _Dropdown<String>(
                  c: c,
                  value: _repeat,
                  items: [
                    DropdownMenuItem(value: 'none', child: Text(l10n.repeatNever)),
                    DropdownMenuItem(value: 'daily', child: Text(l10n.repeatDaily)),
                    DropdownMenuItem(value: 'weekdays', child: Text(l10n.repeatWeekdays)),
                    DropdownMenuItem(value: 'weekly', child: Text(l10n.repeatWeekly)),
                  ],
                  onChanged: (v) => setState(() => _repeat = v ?? 'none'),
                ),
                const SizedBox(height: 14),
              ] else if (widget.task?.seriesId != null) ...[
                Row(children: [
                  Icon(Icons.repeat, size: 16, color: c.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(l10n.repeatActiveLabel,
                        style: TextStyle(fontSize: 12.5, color: c.textDim)),
                  ),
                  TextButton(
                    onPressed: () {
                      context.read<MeridianStore>().stopRecurrence(widget.task!);
                      Navigator.of(context).pop();
                    },
                    style: TextButton.styleFrom(foregroundColor: c.danger),
                    child: Text(l10n.repeatStopAction),
                  ),
                ]),
                const SizedBox(height: 6),
              ],
              FieldLabel(l10n.linkLabel, c: c),
              // URLs must stay LTR regardless of surrounding content —
              // deliberately a plain TextField with an explicit direction
              // here, not MrdBidiTextField.
              Column(
                key: _linkKey,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _linkCtrl,
                    focusNode: _linkFocus,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(color: c.text, fontSize: 13.5),
                    decoration: mrdInputDecoration(c,
                        hint: l10n.taskLinkHint, error: _linkError != null),
                    onChanged: (_) {
                      if (_linkError != null) {
                        setState(() => _linkError = null);
                      }
                    },
                  ),
                  if (_linkError != null) _fieldError(c, _linkError!),
                ],
              ),
              const SizedBox(height: 14),
              FieldLabel(l10n.notesLabel, c: c),
              MrdBidiTextField(
                controller: _notesCtrl,
                maxLines: 2,
                style: TextStyle(color: c.text, fontSize: 13.5),
                decoration: mrdInputDecoration(c, hint: l10n.optionalLabel),
              ),
              const SizedBox(height: 14),
              FieldLabel(l10n.subtasksLabel, c: c),
              for (final sub in _subtasks)
                Row(children: [
                  Checkbox(
                    value: sub.done,
                    visualDensity: VisualDensity.compact,
                    activeColor: c.primary,
                    onChanged: (v) => setState(() {
                      _subtasks = [
                        for (final x in _subtasks)
                          x.id == sub.id ? x.copyWith(done: v ?? false) : x
                      ];
                    }),
                  ),
                  Expanded(
                    child: Text(
                      sub.title,
                      style: TextStyle(
                        color: sub.done ? c.textFaint : c.text,
                        fontSize: 13.5,
                        decoration:
                            sub.done ? TextDecoration.lineThrough : null,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.deleteLabel,
                    onPressed: () => setState(() => _subtasks =
                        _subtasks.where((x) => x.id != sub.id).toList()),
                    icon: Icon(Icons.close, size: 16, color: c.textFaint),
                    visualDensity: VisualDensity.compact,
                  ),
                ]),
              Row(children: [
                Expanded(
                  child: MrdBidiTextField(
                    controller: _subCtrl,
                    maxLines: 1,
                    style: TextStyle(color: c.text, fontSize: 13.5),
                    decoration:
                        mrdInputDecoration(c, hint: l10n.addSubtaskHint),
                  ),
                ),
                IconButton(
                  tooltip: l10n.addWord,
                  onPressed: _addSubtask,
                  icon: Icon(Icons.add_circle_outline, color: c.primary),
                ),
              ]),
              const SizedBox(height: 20),
              Row(
                children: [
                  if (widget.onDelete != null)
                    _confirmingDelete
                        ? Expanded(
                            child: Row(children: [
                              Expanded(
                                  child: Text(l10n.taskDeleteTitle,
                                      style: TextStyle(
                                          fontSize: 12, color: c.textDim))),
                              TextButton(
                                onPressed: widget.onDelete,
                                style: TextButton.styleFrom(
                                    foregroundColor: c.danger),
                                child: Text(l10n.yesDeleteLabel),
                              ),
                              TextButton(
                                onPressed: () =>
                                    setState(() => _confirmingDelete = false),
                                style: TextButton.styleFrom(
                                    foregroundColor: c.textFaint),
                                child: Text(l10n.cancelLabel),
                              ),
                            ]),
                          )
                        : TextButton.icon(
                            onPressed: () =>
                                setState(() => _confirmingDelete = true),
                            style:
                                TextButton.styleFrom(foregroundColor: c.danger),
                            icon: const Icon(Icons.delete_outline, size: 14),
                            label: Text(l10n.deleteLabel),
                          ),
                  if (!_confirmingDelete) ...[
                    const Spacer(),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                          foregroundColor: c.textDim,
                          side: BorderSide(color: c.border)),
                      child: Text(l10n.cancelLabel),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton(
                      onPressed: _submit,
                      style: ElevatedButton.styleFrom(
                          backgroundColor: c.primary,
                          foregroundColor: c.primaryInk),
                      child: Text(isEdit ? l10n.saveChangesButton : l10n.addToDayButton),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Dropdown<T> extends StatelessWidget {
  final MeridianColors c;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  const _Dropdown(
      {required this.c,
      required this.value,
      required this.items,
      required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          dropdownColor: c.surface,
          style: TextStyle(color: c.text, fontSize: 13.5),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

/// What stopped the save: the time runs into a task that is still going on.
class _TimeConflict {
  const _TimeConflict({required this.message, this.freeStart});

  final String message;

  /// The earliest start (minutes since midnight) at which the task fits
  /// without overlapping anything; null when the day has no room left.
  final int? freeStart;
}

/// A tappable time ("5:00 PM") that opens the system time picker. Looks like
/// the other fields of the form.
class _TimeBox extends StatelessWidget {
  final MeridianColors c;
  final String text;
  final String? badge;
  final bool error;
  final VoidCallback onTap;

  const _TimeBox({
    required this.c,
    required this.text,
    required this.onTap,
    this.badge,
    this.error = false,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
              color: error ? c.danger : c.border, width: error ? 1.8 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: AlignmentDirectional.centerStart,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.text, fontSize: 14),
                  ),
                ),
                if (badge != null)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: Text(
                      badge!,
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: c.primaryText),
                    ),
                  ),
                Icon(Icons.schedule, size: 16, color: c.textDim),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
