import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../theme/app_theme.dart';
import 'themed_svg.dart';

/// Empty / zero-data placeholder.
///
/// Without [illustration] it is the original compact card with an icon.
/// With an [illustration] (an SVG under `assets/illustrations/`) it becomes
/// the roomier layout: picture, title, one-line explanation, call to action.
/// The illustration is recoloured at runtime to the current theme (see
/// [ThemedSvg]) so it matches both the light and dark palettes.
class EmptyState extends StatefulWidget {
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData icon;

  /// Asset path of an unDraw-style SVG, e.g.
  /// `assets/illustrations/empty_tasks.svg`. Optional.
  final String? illustration;

  /// Height of the illustration. Tall/portrait artwork looks better a bit
  /// larger than the default.
  final double illustrationHeight;

  const EmptyState({
    super.key,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
    this.icon = Icons.auto_awesome,
    this.illustration,
    this.illustrationHeight = 170,
  });

  @override
  State<EmptyState> createState() => _EmptyStateState();
}

class _EmptyStateState extends State<EmptyState>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final Animation<double> _fade =
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0, 0.04),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Gentle entrance, skipped when the system asks for reduced motion.
    if (MediaQuery.disableAnimationsOf(context)) {
      _ctrl.value = 1;
    } else if (!_ctrl.isCompleted && !_ctrl.isAnimating) {
      _ctrl.forward();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final hasArt = widget.illustration != null;

    final content = Column(
      children: [
        if (hasArt)
          // SVGs are recoloured to the theme; anything else (PNG/WebP, e.g. the
          // mascot artwork) is drawn as is.
          widget.illustration!.endsWith('.svg')
              ? ThemedSvg(
                  asset: widget.illustration!,
                  height: widget.illustrationHeight)
              : SizedBox(
                  height: widget.illustrationHeight,
                  child: Image.asset(
                    widget.illustration!,
                    height: widget.illustrationHeight,
                    fit: BoxFit.contain,
                    // Decode at the size it is drawn, not at full resolution.
                    cacheHeight: (widget.illustrationHeight *
                            MediaQuery.devicePixelRatioOf(context))
                        .round(),
                  ),
                )
        else
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: c.primary.withValues(alpha: 0.12),
            ),
            child: Icon(widget.icon, size: 24, color: c.primary),
          ),
        SizedBox(height: hasArt ? 20 : 14),
        Text(widget.title,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 17, fontWeight: FontWeight.w600, color: c.text)),
        const SizedBox(height: 4),
        Text(widget.subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: c.textDim)),
        if (widget.actionLabel != null) ...[
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: widget.onAction,
            style: ElevatedButton.styleFrom(
              backgroundColor: c.primary,
              foregroundColor: c.primaryInk,
              // Flat, like the app's other buttons (Start, Reset...).
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              padding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            ),
            child: Text(widget.actionLabel!,
                style:
                    const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
          ),
        ],
      ],
    );

    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(
        position: _slide,
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(
              horizontal: 24, vertical: hasArt ? 20 : 28),
          // With an illustration the card chrome is dropped: the picture
          // sits directly on the page, like a proper empty-state screen.
          decoration: hasArt
              ? null
              : BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  color: c.surface,
                  border: Border.all(color: c.border),
                ),
          child: content,
        ),
      ),
    );
  }
}
