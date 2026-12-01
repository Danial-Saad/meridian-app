import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_shell.dart';
import '../constants.dart';
import '../services/notification_service.dart';
import '../store/meridian_store.dart';
import '../theme/app_theme.dart';
import '../widgets/shared/meridian_logo.dart';
import 'onboarding_screen.dart';

// Splash layout constants (logical pixels).
const double _kCardSize = 126; // Glassmorphic emblem size
const double _kLogoZoom = 1.15; // Image scale inside the emblem
const double _kGlowSize = 460; // Ambient glow diameter

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _mainCtrl;
  late final AnimationController _pulseCtrl;
  late final AnimationController _progressCtrl;

  late final Animation<double> _cardScale;
  late final Animation<double> _cardFade;
  late final Animation<double> _textFade;
  late final Animation<Offset> _textSlide;
  late final Animation<double> _bottomFade;
  late final TickerFuture _entranceAnimation;

  @override
  void initState() {
    super.initState();

    _mainCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    );

    _progressCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );

    _cardFade = CurvedAnimation(
      parent: _mainCtrl,
      curve: const Interval(0.0, 0.45, curve: Curves.easeOut),
    );

    _cardScale = Tween<double>(begin: 0.84, end: 1.0).animate(
      CurvedAnimation(
        parent: _mainCtrl,
        curve: const Interval(0.0, 0.60, curve: Curves.easeOutBack),
      ),
    );

    _textFade = CurvedAnimation(
      parent: _mainCtrl,
      curve: const Interval(0.35, 0.75, curve: Curves.easeIn),
    );

    _textSlide = Tween<Offset>(
      begin: const Offset(0, 0.25),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _mainCtrl,
      curve: const Interval(0.35, 0.80, curve: Curves.easeOutCubic),
    ));

    _bottomFade = CurvedAnimation(
      parent: _mainCtrl,
      curve: const Interval(0.55, 0.95, curve: Curves.easeIn),
    );

    _entranceAnimation = _mainCtrl.forward();
    _navigateNext();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      _pulseCtrl.stop();
      _pulseCtrl.value = 0.5;
      _progressCtrl.stop();
      _progressCtrl.value = 0.5;
    } else {
      if (!_pulseCtrl.isAnimating) _pulseCtrl.repeat(reverse: true);
      if (!_progressCtrl.isAnimating) _progressCtrl.repeat();
    }
  }

  Future<void> _navigateNext() async {
    final store = context.read<MeridianStore>();

    await Future.wait([
      store.init(),
      NotificationService.initialize(),
      _entranceAnimation,
    ]);

    store.resyncAllReminders();

    if (!mounted) return;
    await Future.delayed(const Duration(milliseconds: 220));
    if (!mounted) return;

    // The redesigned onboarding (key v2) shows once to everyone who hasn't
    // seen it yet. It used to be skipped (and silently marked as seen) for
    // anyone who already had tasks/habits/resources, which is exactly who
    // opens the app after an update. To show it to fresh installs only,
    // bring back: `if (!seenOnboarding && !store.isFreshInstall &&
    // store.hasAnyData) { markSeen(); seenOnboarding = true; }`.
    final seenOnboarding = await OnboardingScreen.hasBeenSeen();
    if (!mounted) return;

    final nextScreen =
        seenOnboarding ? const AppShell() : const OnboardingScreen();

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, __, ___) => nextScreen,
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _mainCtrl.dispose();
    _pulseCtrl.dispose();
    _progressCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final logoDecodePx = (_kCardSize * _kLogoZoom * dpr).round();

    return Scaffold(
      backgroundColor: c.bg,
      body: Semantics(
        container: true,
        label: 'Meridian, Precision Productivity',
        child: ExcludeSemantics(
          child: Stack(
            fit: StackFit.expand,
            alignment: Alignment.center,
            children: [
              // 1. Soft Ambient Radial Glow
              Center(
                child: FadeTransition(
                  opacity: _cardFade,
                  child: AnimatedBuilder(
                    animation: _pulseCtrl,
                    builder: (_, child) => Transform.scale(
                      scale: 0.94 + 0.12 * _pulseCtrl.value,
                      child: child,
                    ),
                    child: OverflowBox(
                      minWidth: _kGlowSize,
                      maxWidth: _kGlowSize,
                      minHeight: _kGlowSize,
                      maxHeight: _kGlowSize,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              c.primary.withValues(
                                  alpha: c.isDark ? 0.24 : 0.16),
                              c.primary.withValues(
                                  alpha: c.isDark ? 0.08 : 0.04),
                              c.primary.withValues(alpha: 0.0),
                            ],
                            stops: const [0.0, 0.5, 1.0],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // 2. Main Content (Emblem + Brand Title + Subtitle)
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Glassmorphic Emblem Card
                    ScaleTransition(
                      scale: _cardScale,
                      child: FadeTransition(
                        opacity: _cardFade,
                        child: AnimatedBuilder(
                          animation: _pulseCtrl,
                          builder: (context, child) {
                            final pulse = _pulseCtrl.value; // 0..1
                            return Container(
                              width: _kCardSize,
                              height: _kCardSize,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(36),
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    c.isDark
                                        ? c.surface.withValues(alpha: 0.85)
                                        : Colors.white.withValues(alpha: 0.95),
                                    c.isDark
                                        ? c.surfaceHover.withValues(alpha: 0.55)
                                        : Colors.white.withValues(alpha: 0.70),
                                  ],
                                ),
                                border: Border.all(
                                  color: c.isDark
                                      ? c.primary.withValues(alpha: 0.30 + 0.15 * pulse)
                                      : c.primary.withValues(alpha: 0.18 + 0.10 * pulse),
                                  width: 1.5,
                                ),
                                boxShadow: [
                                  // Ambient primary glow
                                  BoxShadow(
                                    color: c.primary.withValues(
                                        alpha: c.isDark
                                            ? 0.26 + 0.12 * pulse
                                            : 0.16 + 0.08 * pulse),
                                    blurRadius: 36 + 12 * pulse,
                                    spreadRadius: 1 + 2 * pulse,
                                    offset: const Offset(0, 10),
                                  ),
                                  // Directional depth drop shadow
                                  BoxShadow(
                                    color: Colors.black.withValues(
                                        alpha: c.isDark ? 0.35 : 0.06),
                                    blurRadius: 14,
                                    offset: const Offset(0, 5),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(34),
                                child: Center(
                                  child: Transform.scale(
                                    scale: _kLogoZoom,
                                    child: Image.asset(
                                      meridianLogoAsset(context),
                                      width: _kCardSize,
                                      height: _kCardSize,
                                      fit: BoxFit.contain,
                                      cacheWidth: logoDecodePx,
                                      cacheHeight: logoDecodePx,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),

                    const SizedBox(height: 28),

                    // Brand Typography
                    SlideTransition(
                      position: _textSlide,
                      child: FadeTransition(
                        opacity: _textFade,
                        child: Column(
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  'Meridian',
                                  style: TextStyle(
                                    fontSize: 34,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.6,
                                    color: c.text,
                                  ),
                                ),
                                Container(
                                  width: 6,
                                  height: 6,
                                  margin: const EdgeInsets.only(left: 3),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: c.primary,
                                    boxShadow: [
                                      BoxShadow(
                                        color: c.primary.withValues(alpha: 0.6),
                                        blurRadius: 6,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'PRECISION PRODUCTIVITY',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 2.8,
                                color: c.textDim.withValues(alpha: 0.85),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // 3. Bottom Loading Pill & Version
              SafeArea(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: FadeTransition(
                      opacity: _bottomFade,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Sleek animated capsule loader
                          SizedBox(
                            width: 120,
                            height: 3.5,
                            child: AnimatedBuilder(
                              animation: _progressCtrl,
                              builder: (context, _) => CustomPaint(
                                painter: _ProgressSweepPainter(
                                  progress: _progressCtrl.value,
                                  color: c.primary,
                                  trackColor: c.isDark
                                      ? c.surfaceHover.withValues(alpha: 0.7)
                                      : c.border.withValues(alpha: 0.5),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'v$kAppVersionName • Designed for Focus',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0.4,
                              color: c.textFaint,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A sleek capsule sweep progress indicator
class _ProgressSweepPainter extends CustomPainter {
  final double progress; // 0.0 to 1.0
  final Color color;
  final Color trackColor;

  _ProgressSweepPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Background track
    final trackRRect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    canvas.drawRRect(trackRRect, Paint()..color = trackColor);

    // Active animated capsule
    final pillWidth = size.width * 0.38;
    final totalTravel = size.width + pillWidth;
    final currentLeft = -pillWidth + (totalTravel * progress);

    final rect = Rect.fromLTWH(currentLeft, 0, pillWidth, size.height);

    canvas.save();
    canvas.clipRRect(trackRRect);

    final activePaint = Paint()
      ..shader = LinearGradient(
        colors: [
          color.withValues(alpha: 0.0),
          color,
          color.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.5, 1.0],
      ).createShader(rect);

    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(size.height / 2)),
      activePaint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ProgressSweepPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.trackColor != trackColor;
}
