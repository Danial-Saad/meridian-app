import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../constants.dart';
import '../../l10n/app_localizations.dart';
import '../../models/domain.dart';
import '../../theme/app_theme.dart';
import '../../utils/format_utils.dart';
import '../../utils/geometry_utils.dart';
import '../shared/soft_card.dart';

/// Diameter used when the day has no tasks at all. The full-width ring would
/// otherwise fill most of the screen just to show "0%" and an empty circle.
const double _kEmptyDayRingSize = 176;

/// Widest the ring is drawn. Full width made it fill most of a phone screen
/// and pushed everything else below the fold; this keeps it the hero of the
/// page without being a wall.
const double _kDayRingMaxSize = 270;

/// Ported from the DayRing function inside DashboardScreen.tsx — the app's
/// signature element. Period-of-day arcs on the outside (night / morning /
/// afternoon / evening), task arcs on the inside sized by actual start time
/// and duration, and a pulsing "now" marker at the current time of day.
class MeridianDayRingCard extends StatefulWidget {
  final List<Task> tasks;
  final DayStats stats;
  final List<CustomCategory> customCategories;

  const MeridianDayRingCard({
    super.key,
    required this.tasks,
    required this.stats,
    this.customCategories = const [],
  });

  @override
  State<MeridianDayRingCard> createState() => _MeridianDayRingCardState();
}

class _MeridianDayRingCardState extends State<MeridianDayRingCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 2500));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Endless pulse: stop it when the system asks for reduced motion
    // (also saves battery on a screen that is open all day).
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulseCtrl.stop();
    } else if (!_pulseCtrl.isAnimating) {
      _pulseCtrl.repeat();
    }
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final l10n = AppLocalizations.of(context)!;
    final now = DateTime.now();
    return SoftCard(
      radius: 26,
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
      child: Column(
        children: [
          Semantics(
            container: true,
            label:
                '${widget.stats.pct}%, ${l10n.tasksDoneLabel(widget.stats.completed, widget.stats.total)}',
            child: ExcludeSemantics(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                      maxWidth: widget.stats.total == 0
                          ? _kEmptyDayRingSize
                          : _kDayRingMaxSize),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final inner = box.maxWidth * 0.56;
                        return AnimatedBuilder(
                          animation: _pulseCtrl,
                          builder: (context, _) => CustomPaint(
                            painter: _DayRingPainter(
                              tasks: widget.tasks,
                              now: now,
                              stats: widget.stats,
                              c: c,
                              pulse: _pulseCtrl.value,
                              customCategories: widget.customCategories,
                            ),
                            // The centre text must stay inside the inner
                            // circle (about 56% of the ring's width). It wraps
                            // to that width and scales down rather than
                            // spilling over the task arcs when the ring is
                            // small or the system font is large.
                            child: Center(
                              child: SizedBox(
                                width: inner,
                                height: inner,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: SizedBox(
                                    width: inner,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text('${widget.stats.pct}%',
                                            style: TextStyle(
                                                fontSize: 34,
                                                fontWeight: FontWeight.w600,
                                                height: 1.15,
                                                color: c.text)),
                                        const SizedBox(height: 4),
                                        Text(
                                            l10n.tasksDoneLabel(
                                                widget.stats.completed,
                                                widget.stats.total),
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                                fontSize: 12, color: c.textDim)),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
          // The explanation and colour key used to sit under the ring on
          // every visit — a sentence plus five legend items for something
          // a person learns once. They now live one tap away.
          const SizedBox(height: 4),
          IconButton(
            tooltip: l10n.dayRingInfoTooltip,
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.info_outline, size: 20, color: c.textFaint),
            onPressed: () => _showHelp(context, c, l10n),
          ),
        ],
      ),
    );
  }

  void _showHelp(BuildContext context, MeridianColors c, AppLocalizations l10n) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.dayRingExplainer,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, height: 1.4, color: c.text)),
              const SizedBox(height: 18),
              Wrap(
                spacing: 16,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  _legendDot(c.periodMorning, l10n.periodMorning, c),
                  _legendDot(c.periodAfternoon, l10n.periodAfternoon, c),
                  _legendDot(c.periodEvening, l10n.periodEvening, c),
                  _legendDot(c.periodNight, l10n.periodNight, c),
                  // Same colour as the dot the ring paints at the current time.
                  _legendDot(c.primary, l10n.dayRingLegendNow, c),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _legendDot(Color color, String label, MeridianColors c) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(fontSize: 12.5, color: c.textDim)),
      ]);
}

class _Period {
  final double from;
  final double to;
  final Color Function(MeridianColors) colorOf;
  const _Period(this.from, this.to, this.colorOf);
}

final _periods = <_Period>[
  _Period(0, 6, (c) => c.periodNight),
  _Period(6, 12, (c) => c.periodMorning),
  _Period(12, 17, (c) => c.periodAfternoon),
  _Period(17, 21, (c) => c.periodEvening),
  _Period(21, 24, (c) => c.periodNight),
];

class _DayRingPainter extends CustomPainter {
  final List<Task> tasks;
  final DateTime now;
  final DayStats stats;
  final MeridianColors c;
  final double pulse;
  final List<CustomCategory> customCategories;

  _DayRingPainter(
      {required this.tasks,
      required this.now,
      required this.stats,
      required this.c,
      required this.pulse,
      this.customCategories = const []});

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 300;
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = 118.0 * scale;
    final taskR = 96.0 * scale;

    for (final p in _periods) {
      final (start, sweep) = arcRadians(hourToAngle(p.from), hourToAngle(p.to));
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: outerR),
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5 * scale
          ..strokeCap = StrokeCap.round
          ..color = p.colorOf(c).withValues(alpha: 0.7),
      );
    }

    // Background track for the 24h task ring: gives visual structure
    canvas.drawCircle(
      center,
      taskR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.5 * scale
        ..color = c.border.withValues(alpha: 0.35),
    );

    for (final t in tasks) {
      final startHour = t.start / 60;
      final endHour = (t.start + t.duration) / 60;
      final color = resolveCategoryInfo(
        t,
        customCategories: customCategories,
      ).color;
      final isSkipped = t.status == TaskStatus.skipped;
      final isCompleted = t.status == TaskStatus.completed;
      final (start, sweep) =
          arcRadians(hourToAngle(startHour), hourToAngle(endHour));
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7 * scale
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(
            alpha: isCompleted
                ? 1
                : isSkipped
                    ? 0.3
                    : 0.5);
      if (isSkipped) {
        _drawDashedArc(canvas, center, taskR, start, sweep, paint);
      } else {
        canvas.drawArc(Rect.fromCircle(center: center, radius: taskR), start,
            sweep, false, paint);
      }
    }

    final nowHours = now.hour + now.minute / 60;
    final nowPoint =
        polarToCartesian(center.dx, center.dy, outerR, hourToAngle(nowHours));

    // Pulsing ring around the "now" dot.
    final pulseR = (9 + pulse * 6) * scale;
    final pulseOpacity = clampDouble(0.6 * (1 - pulse), 0.0, 0.6);
    canvas.drawCircle(
      nowPoint,
      pulseR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 * scale
        ..color = c.primary.withValues(alpha: pulseOpacity),
    );

    // Elegant "now" indicator with surface border
    canvas.drawCircle(nowPoint, 5.5 * scale, Paint()..color = c.surface);
    canvas.drawCircle(nowPoint, 4.0 * scale, Paint()..color = c.primary);
  }

  void _drawDashedArc(Canvas canvas, Offset center, double radius,
      double startRad, double sweepRad, Paint paint) {
    const dashLen = 0.08;
    const gapLen = 0.06;
    var covered = 0.0;
    final total = sweepRad.abs();
    final dir = sweepRad.isNegative ? -1 : 1;
    while (covered < total) {
      final segLen = (dashLen < total - covered) ? dashLen : total - covered;
      canvas.drawArc(Rect.fromCircle(center: center, radius: radius),
          startRad + dir * covered, dir * segLen, false, paint);
      covered += dashLen + gapLen;
    }
  }

  @override
  bool shouldRepaint(covariant _DayRingPainter oldDelegate) => true;
}
