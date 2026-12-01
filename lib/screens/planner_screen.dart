import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart'; // CustomSemanticsAction
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../l10n/app_localizations.dart';
import '../models/domain.dart';
import '../store/meridian_store.dart';
import '../theme/app_theme.dart';
import '../theme/surfaces.dart';
import '../utils/block_nudge.dart';
import '../utils/block_push.dart';
import '../utils/schedule_conflicts.dart';
import '../utils/format_utils.dart';
import '../utils/link_utils.dart';
import '../widgets/shared/confirm_dialog.dart';
import '../widgets/shared/empty_state.dart';
import '../widgets/shared/mrd_checkbox.dart';
import '../widgets/shared/tab_scope.dart';
import '../widgets/tasks/task_modal.dart';

const int _plannerStartHour = 0;
const int _plannerEndHour = 24;
const double _hourHeight = 90.0;
const int _snapMinutes = 15;
const int _minDuration = 15;

double _yFromMinutes(int mins) =>
    ((mins - _plannerStartHour * 60) / 60) * _hourHeight;

class PositionedTask {
  final Task task;
  final int col;
  final int colCount;
  const PositionedTask(
      {required this.task, required this.col, required this.colCount});
}

/// Ported field-for-field from layoutColumns() in PlannerScreen.tsx —
/// assigns overlapping tasks to side-by-side columns instead of stacking.
List<PositionedTask> _layoutColumns(List<Task> tasks) {
  final sorted = [...tasks]..sort((a, b) => a.start.compareTo(b.start));
  final clusters = <List<Task>>[];
  var current = <Task>[];
  var clusterEnd = -1 << 30;
  for (final t in sorted) {
    if (t.start >= clusterEnd) {
      if (current.isNotEmpty) clusters.add(current);
      current = [t];
      clusterEnd = t.start + t.duration;
    } else {
      current.add(t);
      clusterEnd =
          clusterEnd > t.start + t.duration ? clusterEnd : t.start + t.duration;
    }
  }
  if (current.isNotEmpty) clusters.add(current);

  final result = <PositionedTask>[];
  for (final cluster in clusters) {
    final columnEnds = <int>[];
    final colOf = <String, int>{};
    for (final t in cluster) {
      var colIndex = columnEnds.indexWhere((end) => end <= t.start);
      if (colIndex == -1) {
        columnEnds.add(t.start + t.duration);
        colIndex = columnEnds.length - 1;
      } else {
        columnEnds[colIndex] = t.start + t.duration;
      }
      colOf[t.id] = colIndex;
    }
    final colCount = columnEnds.length;
    for (final t in cluster) {
      result
          .add(PositionedTask(task: t, col: colOf[t.id]!, colCount: colCount));
    }
  }
  return result;
}

@visibleForTesting
List<PositionedTask> layoutColumns(List<Task> tasks) => _layoutColumns(tasks);

enum _DragMode { move, resize }

class _DragState {
  final String id;
  final _DragMode mode;
  final Offset startGlobal;
  final int originStart;
  final int originDuration;
  int previewStart;
  int previewDuration;

  _DragState({
    required this.id,
    required this.mode,
    required this.startGlobal,
    required this.originStart,
    required this.originDuration,
  })  : previewStart = originStart,
        previewDuration = originDuration;
}

/// Ported from PlannerScreen.tsx. The desktop version drags with a mouse
/// pointer directly on the block; on a touch screen that gesture collides
/// with the surrounding scroll view, so blocks use long-press-then-drag —
/// the same pattern Flutter's own ReorderableListView uses to pick an item
/// up inside a scrollable list without fighting the scroll gesture.
class PlannerScreen extends StatefulWidget {
  final void Function(int startMin, String date) onSlotClick;

  const PlannerScreen({super.key, required this.onSlotClick});

  @override
  State<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends State<PlannerScreen> {
  late String _selectedDate;
  final _scrollController = ScrollController();
  bool _hasAutoScrolled = false;
  bool _showJumpToNow = false;
  _DragState? _drag;

  @override
  void initState() {
    super.initState();
    _selectedDate = dayKey(DateTime.now());
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  // Only meaningful on today's view (that's the only day with a "now"
  // line at all). Shows a small floating button once you've scrolled far
  // enough from the current-time line that it's no longer obviously one
  // swipe away — mirrors the same offset math the one-time auto-scroll
  // on open already uses, so tapping it lands in the same spot opening
  // the screen fresh would have.
  void _onScroll() {
    if (_selectedDate != dayKey(DateTime.now())) {
      if (_showJumpToNow) setState(() => _showJumpToNow = false);
      return;
    }
    final nowOffset = _yFromMinutes(
        DateTime.now().hour * 60 + DateTime.now().minute);
    final farFromNow = (_scrollController.offset - (nowOffset - 160)).abs() > 200;
    if (farFromNow != _showJumpToNow) {
      setState(() => _showJumpToNow = farFromNow);
    }
  }

  void _scrollToNow() {
    final nowOffset = _yFromMinutes(
        DateTime.now().hour * 60 + DateTime.now().minute);
    _scrollController.animateTo(
      clampDouble(nowOffset - 160, 0, _scrollController.position.maxScrollExtent),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOut,
    );
  }

  void _goToDate(int deltaDays) {
    final d = addDays(parseDayKey(_selectedDate), deltaDays);
    setState(() => _selectedDate = dayKey(d));
  }

  Future<void> _pickDate() async {
    final initial = parseDayKey(_selectedDate);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(initial.year - 3),
      lastDate: DateTime(initial.year + 3),
    );
    if (picked != null) setState(() => _selectedDate = dayKey(picked));
  }

  bool _findCollision(List<Task> tasksForDate, String id, int start,
      int duration, Set<String> willSlide) {
    return tasksForDate.any((t) =>
        t.id != id &&
        !willSlide.contains(t.id) && // pushed out of the way on drop
        t.status != TaskStatus.skipped &&
        t.start < start + duration &&
        t.start + t.duration > start);
  }

  /// "9 AM" / "9 ص" / "09" — same period words as the block times, instead
  /// of a hard-coded English AM/PM that clashed with the Arabic UI.
  String _hourLabel(int h, bool format24, AppLocalizations l10n) {
    if (format24) return pad2(h);
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12 ${h < 12 ? l10n.periodAm : l10n.periodPm}';
  }

  int _snap(double v) => (v / _snapMinutes).round() * _snapMinutes;
  int _clampInt(int v, int min, int max) => v < min ? min : (v > max ? max : v);

  void _startDrag(Task task, _DragMode mode, Offset globalPos) {
    HapticFeedback.mediumImpact();
    setState(() {
      _drag = _DragState(
          id: task.id,
          mode: mode,
          startGlobal: globalPos,
          originStart: task.start,
          originDuration: task.duration);
    });
  }

  void _updateDrag(Offset globalPos) {
    final drag = _drag;
    if (drag == null) return;
    final deltaY = globalPos.dy - drag.startGlobal.dy;
    final deltaMinutes = _snap((deltaY / _hourHeight) * 60);
    setState(() {
      if (drag.mode == _DragMode.move) {
        final wanted = _clampInt(drag.originStart + deltaMinutes,
            _plannerStartHour * 60, _plannerEndHour * 60 - drag.originDuration);
        // A block cannot start while an earlier one is still going on: over a
        // running block the preview (and the drop) starts when it ends.
        drag.previewStart = startAfterRunningBlocks(
          movedId: drag.id,
          start: wanted,
          duration: drag.originDuration,
          others: _spansOf(context
              .read<MeridianStore>()
              .tasks
              .where((t) => t.taskDate == _selectedDate)),
          dayEnd: _plannerEndHour * 60,
        );
        drag.previewDuration = drag.originDuration;
      } else {
        drag.previewDuration = _clampInt(drag.originDuration + deltaMinutes,
            _minDuration, _plannerEndHour * 60 - drag.originStart);
        drag.previewStart = drag.originStart;
      }
    });
  }

  // Screen-reader path for what the long-press drag does: one 15-minute
  // step per action. See nudgeBlock for the clamping rules.
  void _nudge(MeridianStore store, Task task,
      {int startDelta = 0, int durationDelta = 0}) {
    final r = nudgeBlock(
      start: task.start,
      duration: task.duration,
      startDelta: startDelta,
      durationDelta: durationDelta,
      dayStart: _plannerStartHour * 60,
      dayEnd: _plannerEndHour * 60,
      minDuration: _minDuration,
    );
    if (r.start == task.start && r.duration == task.duration) return;
    _commitBlock(store, task, r.start, r.duration);
  }

  /// Completed / skipped tasks are history: they never block anything.
  List<BlockSpan> _spansOf(Iterable<Task> tasks) => [
        for (final t in tasks)
          BlockSpan(
            id: t.id,
            start: t.start,
            duration: t.duration,
            locked: t.status == TaskStatus.completed ||
                t.status == TaskStatus.skipped,
          ),
      ];

  /// Blocks that have to slide later to make room for [id] at
  /// [start]/[duration] (empty when nothing is in the way).
  Map<String, int> _pushedStarts(
      List<Task> sameDay, String id, int start, int duration) {
    return pushFollowing(
      movedId: id,
      movedStart: start,
      movedDuration: duration,
      dayEnd: _plannerEndHour * 60,
      others: [
        for (final t in sameDay)
          if (t.id != id)
            BlockSpan(
              id: t.id,
              start: t.start,
              duration: t.duration,
              locked: t.status == TaskStatus.completed ||
                  t.status == TaskStatus.skipped,
            ),
      ],
    );
  }

  /// Saves a move/resize together with every block it pushes, as one change.
  void _commitBlock(MeridianStore store, Task task, int start, int duration) {
    final sameDay =
        store.tasks.where((t) => t.taskDate == task.taskDate).toList();
    // A move (not a resize, not an untouched start) never lands inside a block
    // that is still running; this also covers the screen-reader "move" actions.
    if (start != task.start) {
      start = startAfterRunningBlocks(
        movedId: task.id,
        start: start,
        duration: duration,
        others: _spansOf(sameDay),
        dayEnd: _plannerEndHour * 60,
      );
    }
    final pushed = _pushedStarts(sameDay, task.id, start, duration);
    final durationOf = {for (final t in sameDay) t.id: t.duration};
    store.rescheduleBlocks({
      task.id: (start: start, duration: duration),
      for (final e in pushed.entries)
        e.key: (start: e.value, duration: durationOf[e.key]!),
    });
  }

  void _endDrag(MeridianStore store) {
    final drag = _drag;
    if (drag == null) return;
    // Collisions are no longer rejected here — the grid already renders
    // overlapping tasks side by side in their own columns (see
    // _layoutColumns), and manually typing an overlapping time in the
    // edit modal has always been allowed. Blocking only the drag-and-drop
    // path was an inconsistency, not a real guardrail: the red tint on
    // the dragged block during the gesture (see _buildTimeBlock) still
    // gives a heads-up that a drop will land on another task.
    // Overlaps are resolved by sliding the following blocks later (see
    // pushFollowing), not left stacked on top of each other.
    final matches = store.tasks.where((t) => t.id == drag.id);
    if (matches.isNotEmpty) {
      _commitBlock(store, matches.first, drag.previewStart, drag.previewDuration);
    }
    setState(() => _drag = null);
  }

  /// Slides the later of two overlapping tasks to when the earlier one ends
  /// (and so on down the day), so nothing starts while another is still going.
  void _fixOverlaps(MeridianStore store, List<Task> tasksForDate) {
    final l10n = AppLocalizations.of(context)!;
    final moves = resolveOverlaps(_spansOf(tasksForDate),
        dayEnd: _plannerEndHour * 60);
    if (moves.isEmpty) return;
    final durationOf = {for (final t in tasksForDate) t.id: t.duration};
    store.rescheduleBlocks({
      for (final e in moves.entries)
        e.key: (start: e.value, duration: durationOf[e.key]!),
    });
    store.notify(ToastKind.success, l10n.plannerOverlapsFixedToast);
  }

  Widget _overlapBanner(MeridianColors c, AppLocalizations l10n,
      MeridianStore store, List<Task> tasksForDate) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
      decoration: BoxDecoration(
        color: c.tint(c.warning),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.warning.withValues(alpha: 0.5)),
      ),
      child: Row(children: [
        Icon(Icons.warning_amber_rounded, size: 18, color: c.warningText),
        const SizedBox(width: 8),
        Expanded(
          child: Text(l10n.plannerOverlapBanner,
              style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                  color: c.warningText)),
        ),
        TextButton(
          onPressed: () => _fixOverlaps(store, tasksForDate),
          child: Text(l10n.plannerFixOverlapsButton,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: c.primaryText)),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final store = watchActiveStore(context);
    final settings = store.settings;
    final l10n = AppLocalizations.of(context)!;
    final now = DateTime.now();
    final todayKey = dayKey(now);
    final isToday = _selectedDate == todayKey;

    final tasksForDate =
        store.tasks.where((t) => t.taskDate == _selectedDate).toList();
    final visibleTasks = tasksForDate
        .where((t) =>
            t.start >= _plannerStartHour * 60 && t.start < _plannerEndHour * 60)
        .toList();
    final positioned = _layoutColumns(visibleTasks);

    // While a block is being dragged, the blocks it would push slide in the
    // preview too, so what you see is what the drop will do.
    final drag = _drag;
    final pushedPreview = drag == null
        ? const <String, int>{}
        : _pushedStarts(
            tasksForDate, drag.id, drag.previewStart, drag.previewDuration);

    final nowMinutes = now.hour * 60 + now.minute;
    final nowOffset = _yFromMinutes(nowMinutes);
    final showNowLine = isToday &&
        nowMinutes >= _plannerStartHour * 60 &&
        nowMinutes <= _plannerEndHour * 60;

    if (showNowLine && !_hasAutoScrolled) {
      _hasAutoScrolled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(clampDouble(
              nowOffset - 160, 0, _scrollController.position.maxScrollExtent));
        }
      });
    }

    final selectedDt = parseDayKey(_selectedDate);
    final dateLabel = isToday
        ? l10n.todayWord
        : DateFormat('EEEE, MMMM d', Localizations.localeOf(context).languageCode)
            .format(selectedDt);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.plannerTitle,
                style: TextStyle(
                    fontSize: 24, fontWeight: FontWeight.w600, color: c.text)),
            const SizedBox(height: 4),
            Text(l10n.plannerHint,
                style: TextStyle(fontSize: 12.5, color: c.textDim)),
            const SizedBox(height: 12),
            Row(children: [
              _navBtn(c, Icons.chevron_left, () => _goToDate(-1),
                  tooltip: l10n.previousDayTooltip),
              const SizedBox(width: 6),
              Expanded(
                child: InkWell(
                  onTap: _pickDate,
                  borderRadius: BorderRadius.circular(9),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: c.border),
                      color: isToday ? c.primaryBg : c.surface,
                    ),
                    child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.calendar_month,
                              size: 14, color: isToday ? c.primaryText : c.text),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(dateLabel,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: isToday ? c.primaryText : c.text)),
                          ),
                        ]),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _navBtn(c, Icons.chevron_right, () => _goToDate(1),
                  tooltip: l10n.nextDayTooltip),
              if (!isToday) ...[
                const SizedBox(width: 6),
                _navBtn(c, Icons.today,
                    () => setState(() => _selectedDate = todayKey),
                    tooltip: l10n.jumpToTodayTooltip),
              ],
            ]),
            const SizedBox(height: 14),
            if (hasOverlaps(_spansOf(tasksForDate)))
              _overlapBanner(c, l10n, store, tasksForDate),
            if (visibleTasks.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: EmptyState(
                  title: l10n.dashboardClearTitle,
                  subtitle: l10n.plannerEmptySubtitle,
                  // The timeline below must stay usable, so the picture is
                  // small and is skipped entirely on short screens.
                  illustration: MediaQuery.sizeOf(context).height >= 700
                      ? 'assets/illustrations/empty_planner.svg'
                      : null,
                  illustrationHeight: 110,
                ),
              ),
            Expanded(
              child: Stack(children: [
                GestureDetector(
                // Same forward/back semantics as the chevron buttons right
                // next to this grid: a left swipe reveals the next day
                // (same direction as tapping chevron_right), a right swipe
                // goes back — independent of text directionality, since
                // this is a physical swipe gesture on a timeline, not text.
                onHorizontalDragEnd: (details) {
                  final v = details.primaryVelocity ?? 0;
                  if (v.abs() < 200) return;
                  _goToDate(v < 0 ? 1 : -1);
                },
                child: Container(
                  decoration: BoxDecoration(
                      border: Border.all(color: c.border),
                      borderRadius: BorderRadius.circular(16),
                      color: c.surface),
                  child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: LayoutBuilder(builder: (context, constraints) {
                    const totalHeight =
                        (_plannerEndHour - _plannerStartHour) * _hourHeight;
                    final usableWidth = constraints.maxWidth - 88;
                    return SingleChildScrollView(
                      controller: _scrollController,
                      physics: _drag == null
                          ? const ClampingScrollPhysics()
                          : const NeverScrollableScrollPhysics(),
                      child: SizedBox(
                        height: totalHeight,
                        width: constraints.maxWidth,
                        child: Stack(children: [
                          for (var h = _plannerStartHour;
                              h < _plannerEndHour;
                              h++)
                            Positioned(
                              top: (h - _plannerStartHour) * _hourHeight,
                              left: 0,
                              right: 0,
                              height: _hourHeight,
                              child: Container(
                                decoration: BoxDecoration(
                                    border: Border(
                                        top: BorderSide(color: c.border))),
                                child: Row(children: [
                                  SizedBox(
                                    width: 60,
                                    child: Padding(
                                      // Directional: the label column is on the
                                      // leading side (right in Arabic), so its
                                      // padding/alignment must flip with it.
                                      padding: const EdgeInsetsDirectional.only(
                                          top: 6, end: 8),
                                      child: Text(
                                        _hourLabel(h, settings.timeFormat24, l10n),
                                        textAlign: TextAlign.end,
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: c.textFaint,
                                            fontFamily: 'monospace'),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: InkWell(
                                      onTap: () => widget.onSlotClick(
                                          h * 60, _selectedDate),
                                      child: const SizedBox.expand(),
                                    ),
                                  ),
                                ]),
                              ),
                            ),
                          if (showNowLine)
                            PositionedDirectional(
                              top: nowOffset,
                              start: 60,
                              end: 12,
                              child: IgnorePointer(
                                child: Row(children: [
                                  Container(
                                      width: 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                          color: c.danger,
                                          shape: BoxShape.circle)),
                                  Expanded(
                                      child: Container(
                                          height: 1.5,
                                          color:
                                              c.danger.withValues(alpha: 0.7))),
                                ]),
                              ),
                            ),
                          for (final p in positioned)
                            _buildTimeBlock(context, c, store, p, tasksForDate,
                                usableWidth, settings, pushedPreview),
                        ]),
                      ),
                    );
                  }),
                ),
              ),
              ),
              if (isToday && _showJumpToNow)
                PositionedDirectional(
                  end: 12,
                  bottom: 12,
                  child: Material(
                    color: c.primary,
                    borderRadius: BorderRadius.circular(20),
                    elevation: 3,
                    child: InkWell(
                      onTap: _scrollToNow,
                      borderRadius: BorderRadius.circular(20),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 9),
                        child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.access_time,
                                  size: 15, color: c.primaryInk),
                              const SizedBox(width: 6),
                              Text(l10n.jumpToNowTooltip,
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: c.primaryInk)),
                            ]),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _navBtn(MeridianColors c, IconData icon, VoidCallback onTap,
      {required String tooltip}) {
    // A11Y FIX: was a bare icon+InkWell with no label at all — a screen
    // reader had nothing to announce for "previous day" / "next day" /
    // "jump to today". Tooltip both fixes that (Tooltip auto-provides the
    // Semantics label) and adds a normal long-press hint for sighted users.
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: c.border),
              color: c.surface),
          child: Icon(icon, size: 18, color: c.textDim),
        ),
      ),
    );
  }

  Widget _buildTimeBlock(
    BuildContext context,
    MeridianColors c,
    MeridianStore store,
    PositionedTask p,
    List<Task> tasksForDate,
    double usableWidth,
    UserSettings settings,
    Map<String, int> pushedPreview,
  ) {
    final isDragging = _drag?.id == p.task.id;
    final start = isDragging
        ? _drag!.previewStart
        : (pushedPreview[p.task.id] ?? p.task.start);
    final duration = isDragging ? _drag!.previewDuration : p.task.duration;
    final top = _yFromMinutes(start);
    final height =
        clampDouble((duration / 60) * _hourHeight, 26.0, double.infinity);
    final collides = isDragging &&
        _findCollision(
            tasksForDate, p.task.id, start, duration, pushedPreview.keys.toSet());

    final widthPct = 100 / p.colCount;
    final leftPct = p.col * widthPct;
    final left = 76 + (leftPct / 100) * usableWidth;
    final width = (widthPct / 100) * usableWidth - 4;

    final cat = resolveCategoryInfo(
      p.task,
      customCategories: settings.customCategories,
      context: context,
    );
    final pri = kPriorities[p.task.priority]!;
    final completed = p.task.status == TaskStatus.completed;
    final inProgress = p.task.status == TaskStatus.inProgress;
    // BUG FIX (reported: a real overflow banner — "BOTTOM OVERFLOWED BY
    // 4.0 PIXELS" — rendered directly inside a task block on the Planner
    // grid). The non-compact layout below shows two rows (the icon/title
    // row, plus a start–end time subtitle) inside vertical padding of 7px
    // top + 7px bottom. Working out roughly what that actually needs to
    // fit — ~18-20px for row 1, ~13-14px for row 2, 1px of spacing
    // between them, plus the 14px of padding — lands right around 46-49px
    // *before accounting for real font-metric rounding*, which is exactly
    // where the old `height < 46` cutoff drew the line: it let blocks in
    // with essentially zero margin for error. `_hourHeight` is 68px/hr,
    // so `height` crosses 46px around a 40-minute task — a completely
    // ordinary duration (this bug's repro was a task named "Break").
    // Raised to 56 (~49-minute task) for real breathing room: anything
    // under that now safely takes the single-row "compact" layout (which
    // has no overflow risk — it has no second row at all, and centers its
    // one row vertically), at the cost of not showing the time-range
    // subtitle on some medium-length tasks that could technically have
    // fit it.
    final compact = height < 56;
    final l10n = AppLocalizations.of(context)!;

    // PositionedDirectional: the hour labels sit on the leading side, so in
    // Arabic (RTL) the blocks must start from the RIGHT, after the labels —
    // with a physical `left` they were drawn underneath them.
    return PositionedDirectional(
      top: top,
      start: left,
      width: width < 40 ? 40 : width,
      height: height,
      // Long-press-and-drag cannot be done with a screen reader, so the
      // same moves are offered as accessibility actions (TalkBack: the
      // actions menu on a block).
      child: Semantics(
        container: true,
        customSemanticsActions: {
          CustomSemanticsAction(label: l10n.plannerMoveEarlier): () =>
              _nudge(store, p.task, startDelta: -_snapMinutes),
          CustomSemanticsAction(label: l10n.plannerMoveLater): () =>
              _nudge(store, p.task, startDelta: _snapMinutes),
          CustomSemanticsAction(label: l10n.plannerMakeLonger): () =>
              _nudge(store, p.task, durationDelta: _snapMinutes),
          CustomSemanticsAction(label: l10n.plannerMakeShorter): () =>
              _nudge(store, p.task, durationDelta: -_snapMinutes),
        },
        child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: isDragging
            ? null
            : () => _openEdit(context, store, p.task, settings),
        onLongPressStart: (d) =>
            _startDrag(p.task, _DragMode.move, d.globalPosition),
        onLongPressMoveUpdate: (d) => _updateDrag(d.globalPosition),
        onLongPressEnd: (_) => _endDrag(store),
        child: Container(
          padding: EdgeInsets.symmetric(
              horizontal: compact ? 8 : 10, vertical: compact ? 4 : 7),
          decoration: BoxDecoration(
            color: collides
                ? c.danger.withValues(alpha: 0.14)
                : completed
                    ? c.textFaint.withValues(alpha: 0.06)
                    : cat.color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
                color: collides
                    ? c.danger
                    : completed
                        ? c.border
                        : cat.color.withValues(alpha: 0.33)),
            boxShadow: isDragging
                ? [
                    BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 12)
                  ]
                : null,
          ),
          child: Stack(
            children: [
              PositionedDirectional(
                  start: -10,
                  top: -7,
                  bottom: -7,
                  width: 3,
                  child: Container(color: collides ? c.danger : cat.color)),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: compact
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  Row(children: [
                    MrdCheckbox(
                        checked: completed,
                        onTap: () => store.toggleTaskComplete(p.task.id),
                        size: 15,
                        // Planner packs blocks tightly (only a 7px gap
                        // before the next element, sometimes stacked right
                        // above/below another block), so the default 32px
                        // tap halo would risk overlapping a neighbor's own
                        // touch target. 22px is still a real improvement
                        // (~2x the tappable area of the 15px original)
                        // without eating into surrounding blocks.
                        tapTargetSize: 22),
                    const SizedBox(width: 5),
                    // Shape cue alongside the color, not a replacement for
                    // it — see the comment on CategoryInfo.icon.
                    Tooltip(
                      message: cat.label,
                      child: cat.emoji != null
                          ? Text(cat.emoji!,
                              style: TextStyle(fontSize: compact ? 10 : 12))
                          : Icon(cat.icon,
                              size: compact ? 10 : 12,
                              color: completed ? c.textFaint : cat.color),
                    ),
                    if (!compact && inProgress) ...[
                      const SizedBox(width: 4),
                      Tooltip(
                        message: l10n.statusInProgress,
                        child: Icon(Icons.play_circle_outline,
                            size: 12, color: c.primary),
                      ),
                    ],
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        p.task.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: compact ? 12 : 13,
                          fontWeight: FontWeight.w600,
                          decoration:
                              completed ? TextDecoration.lineThrough : null,
                          color: completed ? c.textFaint : c.text,
                        ),
                      ),
                    ),
                    if (!compact && p.task.priority == TaskPriority.urgent)
                      Container(
                        margin: const EdgeInsetsDirectional.only(start: 4),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                            color: pri.color.withValues(alpha: 0.13),
                            borderRadius: BorderRadius.circular(5)),
                        child: Text(l10n.urgentBadge,
                            style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: pri.color)),
                      ),
                    if (!compact && p.task.link != null)
                      Tooltip(
                        message: l10n.openLinkLabel,
                        child: InkWell(
                          onTap: () => openTaskLink(context, p.task.link!, l10n),
                          child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(Icons.open_in_new,
                                  size: 13, color: c.textFaint)),
                        ),
                      ),
                    Tooltip(
                      message: l10n.deleteLabel,
                      child: InkWell(
                        onTap: () => showMrdConfirm(
                          context,
                          title: l10n.timeBlockDeleteTitle,
                          description: l10n.timeBlockDeleteDesc(p.task.title),
                          confirmLabel: l10n.deleteLabel,
                          onConfirm: () => store.deleteTask(p.task.id),
                        ),
                        child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(Icons.delete_outline,
                              size: compact ? 12 : 13, color: c.textFaint)),
                      ),
                    ),
                  ]),
                  if (!compact)
                    Padding(
                      padding:
                          const EdgeInsetsDirectional.only(start: 22, top: 1),
                      child: Text(
                        '${minutesToLabel(p.task.start, l10n, settings.timeFormat24)} – ${minutesToLabel(p.task.start + p.task.duration, l10n, settings.timeFormat24)}',
                        style: TextStyle(
                            fontSize: 10.5,
                            color: c.textFaint,
                            fontFamily: 'monospace'),
                      ),
                    ),
                ],
              ),
              // Resize handle.
              Positioned(
                left: 0,
                right: 0,
                bottom: -6,
                height: 18,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onLongPressStart: (d) =>
                      _startDrag(p.task, _DragMode.resize, d.globalPosition),
                  onLongPressMoveUpdate: (d) => _updateDrag(d.globalPosition),
                  onLongPressEnd: (_) => _endDrag(store),
                  child: Center(
                    child: Container(
                        width: 32,
                        height: 4,
                        decoration: BoxDecoration(
                            color: cat.color
                                .withValues(alpha: isDragging ? 0.9 : 0.45),
                            borderRadius: BorderRadius.circular(2))),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  void _openEdit(BuildContext context, MeridianStore store, Task task,
      UserSettings settings) {
    showTaskModal(
      context,
      mode: 'edit',
      task: task,
      presetDate: task.taskDate,
      timeFormat24: settings.timeFormat24,
      onSave: (data) => store.updateTask(
          task.id,
          (current) => current.copyWith(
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
          title: l10n.timeBlockDeleteTitle,
          description: l10n.timeBlockDeleteDesc(task.title),
          confirmLabel: l10n.deleteLabel,
          onConfirm: () => store.deleteTask(task.id),
        );
      },
    );
  }
}
