import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';

/// One stop of the guided tour: a place in the app and what it is for.
class TourStep {
  const TourStep({
    required this.icon,
    required this.title,
    required this.body,
    required this.points,
    this.targetKey,
    this.tab,
  });

  final IconData icon;
  final String title;

  /// One sentence on what this place is.
  final String body;

  /// A few short things a person can do there.
  final List<String> points;

  /// The widget the arrow points at (a bottom tab or a top-bar icon). When it
  /// is not on screen the card is simply shown without an arrow.
  final GlobalKey? targetKey;

  /// The bottom tab to bring up behind the card, if any.
  final int? tab;
}

/// Opens the guided tour over whatever is on screen.
///
/// The tour dims the app, lights up the target of the current step, draws an
/// arrow from Alex's card to it, and calls [onStep] whenever a step is
/// reached so the caller can switch tabs behind the card. It lives in its own
/// route, so the system back button closes it.
Future<void> showAppTour(
  BuildContext context, {
  required List<TourStep> steps,
  void Function(TourStep step)? onStep,
}) {
  assert(steps.isNotEmpty, 'A tour needs at least one step');
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: AppLocalizations.of(context)!.tourTitle,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (context, animation, secondaryAnimation) =>
        _AppTour(steps: steps, onStep: onStep),
    transitionBuilder: (context, animation, secondaryAnimation, child) =>
        FadeTransition(opacity: animation, child: child),
  );
}

class _AppTour extends StatefulWidget {
  const _AppTour({required this.steps, this.onStep});

  final List<TourStep> steps;
  final void Function(TourStep step)? onStep;

  @override
  State<_AppTour> createState() => _AppTourState();
}

class _AppTourState extends State<_AppTour>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  int _index = 0;

  TourStep get _step => widget.steps[_index];

  @override
  void initState() {
    super.initState();
    // Bring up the first stop's tab once the tour is on screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onStep?.call(_step);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The pulsing ring is skipped when the system asks for reduced motion.
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  void _go(int delta) {
    final next = math.max(0, math.min(widget.steps.length - 1, _index + delta));
    if (next == _index) return;
    setState(() => _index = next);
    widget.onStep?.call(_step);
  }

  void _close() => Navigator.of(context).pop();

  /// Where the target sits on screen right now, or null when it is not built
  /// (for example the bottom bar while a focus session hides it).
  Rect? _targetRect(GlobalKey? key) {
    final render = key?.currentContext?.findRenderObject();
    if (render is! RenderBox || !render.attached || !render.hasSize) {
      return null;
    }
    return render.localToGlobal(Offset.zero) & render.size;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final isLast = _index == widget.steps.length - 1;

    return Material(
      type: MaterialType.transparency,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final pad = MediaQuery.paddingOf(context);
          final target = _targetRect(_step.targetKey);
          const gap = 56.0;
          const margin = 16.0;

          // How the card sits against its target:
          //  - beside: a wide window, where the targets live in a sidebar, so
          //    the card goes next to the item with a sideways arrow;
          //  - below / above: a phone, where the targets are in the top bar
          //    (card below it) or the bottom bar (card above it);
          //  - centred: no target on screen.
          final beside = target != null &&
              size.width >= 900 &&
              target.width < 400 &&
              (target.center.dx < size.width * 0.3 ||
                  target.center.dx > size.width * 0.7);
          final targetOnTop =
              target != null && target.center.dy < size.height / 2;
          final onStart = target != null && target.center.dx < size.width / 2;

          double? cardTop;
          double? cardBottom;
          Offset? arrowFrom;
          Offset? arrowTo;
          double maxHeight;
          if (target == null) {
            maxHeight = size.height - pad.top - pad.bottom - margin * 2;
          } else if (beside) {
            maxHeight = size.height - pad.top - pad.bottom - margin * 2;
            final y = target.center.dy;
            if (onStart) {
              arrowFrom = Offset(target.right + gap, y);
              arrowTo = Offset(target.right + 18, y);
            } else {
              arrowFrom = Offset(target.left - gap, y);
              arrowTo = Offset(target.left - 18, y);
            }
          } else {
            final x = target.center.dx.clamp(32.0, size.width - 32.0);
            if (targetOnTop) {
              cardTop = target.bottom + gap;
              maxHeight = size.height - cardTop - pad.bottom - margin;
              arrowFrom = Offset(x, cardTop);
              arrowTo = Offset(x, target.bottom + 18);
            } else {
              cardBottom = size.height - target.top + gap;
              maxHeight = target.top - gap - pad.top - margin;
              arrowFrom = Offset(x, target.top - gap);
              arrowTo = Offset(x, target.top - 18);
            }
          }
          maxHeight = math.max(180.0, maxHeight);

          final card = ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight, maxWidth: 520),
            child: _TourCard(
              step: _step,
              index: _index,
              total: widget.steps.length,
              onBack: _index == 0 ? null : () => _go(-1),
              onNext: isLast ? _close : () => _go(1),
              onSkip: isLast ? null : _close,
            ),
          );

          return Stack(
            children: [
              // Dimmed app with a lit hole around the target, plus the arrow.
              // It also swallows taps so the app underneath stays untouched.
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {},
                  child: AnimatedBuilder(
                    animation: _pulse,
                    builder: (context, _) => CustomPaint(
                      painter: _TourPainter(
                        hole: target,
                        scrim: Colors.black.withValues(alpha: 0.76),
                        accent: c.primary,
                        pulse: _pulse.value,
                        arrowFrom: arrowFrom,
                        arrowTo: arrowTo,
                      ),
                    ),
                  ),
                ),
              ),
              if (target == null)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: margin),
                    child: card,
                  ),
                )
              else if (beside)
                Positioned(
                  left: onStart ? target.right + gap : null,
                  right: onStart ? null : size.width - target.left + gap,
                  top: pad.top + margin,
                  bottom: pad.bottom + margin,
                  width: math.min(
                    520.0,
                    onStart
                        ? size.width - target.right - gap - margin
                        : target.left - gap - margin,
                  ),
                  // Level with the item, whichever row of the sidebar it is.
                  child: Align(
                    alignment: Alignment(
                      onStart ? -1 : 1,
                      (target.center.dy / size.height) * 2 - 1,
                    ),
                    child: card,
                  ),
                )
              else
                Positioned(
                  left: margin,
                  right: margin,
                  top: cardTop,
                  bottom: cardBottom,
                  child: Align(heightFactor: 1, child: card),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Paints the dimmed screen with a rounded hole around the target, a pulsing
/// ring on its edge, and a curved arrow pointing at it.
class _TourPainter extends CustomPainter {
  const _TourPainter({
    required this.hole,
    required this.scrim,
    required this.accent,
    required this.pulse,
    this.arrowFrom,
    this.arrowTo,
  });

  final Rect? hole;
  final Color scrim;
  final Color accent;
  final double pulse;
  final Offset? arrowFrom;
  final Offset? arrowTo;

  @override
  void paint(Canvas canvas, Size size) {
    final screen = Path()..addRect(Offset.zero & size);
    final target = hole;
    if (target == null) {
      canvas.drawPath(screen, Paint()..color = scrim);
    } else {
      final lit = RRect.fromRectAndRadius(
        target.inflate(6),
        const Radius.circular(18),
      );
      final dimmed = Path.combine(
        PathOperation.difference,
        screen,
        Path()..addRRect(lit),
      );
      canvas.drawPath(dimmed, Paint()..color = scrim);
      canvas.drawRRect(
        lit,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = accent,
      );
      final ring = RRect.fromRectAndRadius(
        target.inflate(6 + 6 * pulse),
        Radius.circular(18 + 6 * pulse),
      );
      canvas.drawRRect(
        ring,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = accent.withValues(alpha: 0.6 * (1 - pulse)),
      );
    }

    final from = arrowFrom;
    final to = arrowTo;
    if (from != null && to != null) _paintArrow(canvas, from, to);
  }

  void _paintArrow(Canvas canvas, Offset from, Offset to) {
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    // A gentle curve rather than a ruler-straight line.
    final delta = to - from;
    final length = delta.distance;
    final normal =
        length == 0 ? Offset.zero : Offset(-delta.dy, delta.dx) / length;
    final bend = Offset((from.dx + to.dx) / 2, (from.dy + to.dy) / 2) +
        normal * 24;
    canvas.drawPath(
      Path()
        ..moveTo(from.dx, from.dy)
        ..quadraticBezierTo(bend.dx, bend.dy, to.dx, to.dy),
      paint,
    );
    // The head follows the direction the curve is travelling at its end.
    final angle = math.atan2(to.dy - bend.dy, to.dx - bend.dx);
    const head = 14.0;
    for (final side in const [-0.5, 0.5]) {
      canvas.drawLine(
        to,
        Offset(
          to.dx - head * math.cos(angle + side),
          to.dy - head * math.sin(angle + side),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_TourPainter old) =>
      old.hole != hole ||
      old.scrim != scrim ||
      old.accent != accent ||
      old.pulse != pulse ||
      old.arrowFrom != arrowFrom ||
      old.arrowTo != arrowTo;
}

/// Alex's card: what this place is, what you can do there, and the controls.
class _TourCard extends StatelessWidget {
  const _TourCard({
    required this.step,
    required this.index,
    required this.total,
    required this.onNext,
    this.onBack,
    this.onSkip,
  });

  final TourStep step;
  final int index;
  final int total;
  final VoidCallback onNext;
  final VoidCallback? onBack;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final l10n = AppLocalizations.of(context)!;
    final isLast = index == total - 1;

    return Material(
      color: c.surface,
      elevation: 12,
      shadowColor: Colors.black,
      borderRadius: BorderRadius.circular(22),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: c.border),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: c.primaryBg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(step.icon, size: 18, color: c.primaryText),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      step.title,
                      style: TextStyle(
                        color: c.text,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (onSkip != null)
                    TextButton(
                      onPressed: onSkip,
                      child: Text(l10n.skipButtonLabel),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: (index + 1) / total,
                  minHeight: 4,
                  backgroundColor: c.border,
                  color: c.primary,
                ),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: SingleChildScrollView(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ExcludeSemantics(
                        child: Image.asset(
                          'assets/illustrations/mascot_welcome.webp',
                          height: 112,
                          cacheHeight: 336,
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              step.body,
                              style: TextStyle(
                                color: c.text,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              l10n.tourYouCan,
                              style: TextStyle(
                                color: c.textFaint,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            for (final point in step.points)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Icon(
                                        Icons.check_circle_outline,
                                        size: 15,
                                        color: c.primary,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        point,
                                        style: TextStyle(
                                          color: c.textDim,
                                          fontSize: 13,
                                          height: 1.35,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    '${index + 1} / $total',
                    style: TextStyle(
                      color: c.textFaint,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  if (onBack != null)
                    TextButton(
                      onPressed: onBack,
                      child: Text(l10n.backButton),
                    ),
                  const SizedBox(width: 6),
                  FilledButton(
                    onPressed: onNext,
                    style: FilledButton.styleFrom(
                      backgroundColor: c.primary,
                      foregroundColor: c.primaryInk,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(isLast
                            ? l10n.tourDoneButton
                            : l10n.onboardingNextButton),
                        if (!isLast) ...[
                          const SizedBox(width: 6),
                          // Material's arrow icons flip by themselves in
                          // right-to-left languages.
                          const Icon(Icons.arrow_forward_rounded, size: 18),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
