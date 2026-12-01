import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../theme/app_theme.dart';

/// Ported from Buttons.tsx's <Pill>. A small toggle chip used for filters.
class MrdPill extends StatelessWidget {
  final bool active;
  final VoidCallback onTap;
  final String label;
  final Color? dot;

  const MrdPill({super.key, required this.active, required this.onTap, required this.label, this.dot});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: active ? c.primaryText : c.border),
            color: active ? c.primaryBg : Colors.transparent,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dot != null) ...[
                Container(width: 6, height: 6, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: active ? c.primaryText : c.textDim,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ported from Buttons.tsx's <IconButton>. A labeled pill-shaped button.
class MrdIconButton extends StatelessWidget {
  final VoidCallback? onTap;
  final IconData icon;
  final String label;
  final bool primary;
  final bool success;
  // Fill the width it is given (inside an Expanded) instead of hugging
  // its content.
  final bool expand;

  const MrdIconButton({
    super.key,
    required this.onTap,
    required this.icon,
    required this.label,
    this.primary = false,
    this.success = false,
    this.expand = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final disabled = onTap == null;
    final borderColor = primary ? c.primary : success ? c.success : c.border;
    final bgColor = primary ? c.primary : success ? c.success.withValues(alpha: 0.14) : c.surface;
    // Plain success green on its own 14% tint is only ~2.5:1 on a light
    // background; darken the text there (dark themes keep the bright green).
    final lightBg = ThemeData.estimateBrightnessForColor(c.bg) == Brightness.light;
    final successFg = lightBg
        ? Color.alphaBlend(Colors.black.withValues(alpha: 0.4), c.success)
        : c.success;
    final fgColor = primary ? c.primaryInk : success ? successFg : c.text;
    return Opacity(
      opacity: disabled ? 0.5 : 1,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            alignment: expand ? Alignment.center : null,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
              color: bgColor,
            ),
            // FittedBox(scaleDown): if icon + label are ever wider than the
            // button (long Arabic/Russian label, large system font size,
            // narrow phone) the content shrinks to fit instead of showing
            // the red "RIGHT OVERFLOWED" stripe. At normal sizes it is
            // untouched.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 15, color: fgColor),
                  const SizedBox(width: 7),
                  Text(label, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: fgColor)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ported from Buttons.tsx's <IconOnlyButton>. A bare icon action control.
class MrdIconOnlyButton extends StatelessWidget {
  final VoidCallback onTap;
  final IconData icon;
  final String label;
  final double size;
  final bool danger;
  // UI FIX (audit report #8): this whole widget's tap target used to be
  // the same 36x36 box as its visual footprint — under Android's
  // recommended 48dp minimum touch target. Three of these sit close
  // together on every habit card (edit / pause / delete), one of them
  // destructive, so a cramped hit target there is a real mis-tap risk,
  // not just a guideline nitpick. Same OverflowBox technique already
  // established in MrdCheckbox for exactly this problem: the tap target
  // grows, the visible icon and the surrounding layout (every Row that
  // already assumes this widget occupies 36x36) stay exactly as they
  // were — nothing shifts. Default is 44, not the full 48: with zero
  // gap between adjacent buttons (as on the habit card), overflowing
  // hit areas from neighboring buttons would start overlapping each
  // other past a certain size — 44 (4px of overflow per side) was
  // chosen together with the small gap added between the habit card's
  // three buttons (see habits_screen.dart) so neither button's tap
  // area encroaches on its neighbor's.
  final double tapTargetSize;

  const MrdIconOnlyButton({
    super.key,
    required this.onTap,
    required this.icon,
    required this.label,
    this.size = 15,
    this.danger = false,
    this.tapTargetSize = 44,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final color = danger ? c.danger : c.textFaint;
    // BUG FIX (flutter analyze): `36` here is an int literal, and
    // `tapTargetSize` is a double — the ternary's inferred type was
    // `num`, not `double`, which OverflowBox's minWidth/minHeight/
    // maxWidth/maxHeight (typed `double?`) rejected outright. `36.0`
    // keeps both branches the same type.
    final hitSize = tapTargetSize > 36 ? tapTargetSize : 36.0;
    return Tooltip(
      message: label,
      child: SizedBox(
        width: 36,
        height: 36,
        child: OverflowBox(
          minWidth: hitSize,
          minHeight: hitSize,
          maxWidth: hitSize,
          maxHeight: hitSize,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(9),
              child: Center(child: Icon(icon, size: size, color: color)),
            ),
          ),
        ),
      ),
    );
  }
}
enum MrdButtonType { primary, success, danger, outlined, text }

class MrdButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final MrdButtonType type;
  final EdgeInsetsGeometry padding;

  const MrdButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.type = MrdButtonType.primary,
    this.padding = const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
  });

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    
    if (type == MrdButtonType.outlined) {
      final style = OutlinedButton.styleFrom(
        foregroundColor: c.textDim,
        side: BorderSide(color: c.border),
        padding: padding,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      );
      if (icon != null) {
        return OutlinedButton.icon(onPressed: onPressed, icon: Icon(icon, size: 18), label: Text(label), style: style);
      }
      return OutlinedButton(onPressed: onPressed, style: style, child: Text(label));
    } 
    
    if (type == MrdButtonType.text) {
      final style = TextButton.styleFrom(
        foregroundColor: c.textDim,
        padding: padding,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      );
      if (icon != null) {
        return TextButton.icon(onPressed: onPressed, icon: Icon(icon, size: 18), label: Text(label), style: style);
      }
      return TextButton(onPressed: onPressed, style: style, child: Text(label));
    }
    
    Color bg = c.primary;
    Color fg = c.primaryInk;
    if (type == MrdButtonType.success) {
      bg = c.success;
      fg = Colors.black;
    } else if (type == MrdButtonType.danger) {
      bg = c.danger;
      fg = Colors.white;
    }
    
    final style = ElevatedButton.styleFrom(
      backgroundColor: bg,
      foregroundColor: fg,
      padding: padding,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
    );
    
    if (icon != null) {
      return ElevatedButton.icon(onPressed: onPressed, icon: Icon(icon, size: 18), label: Text(label, overflow: TextOverflow.ellipsis, maxLines: 1), style: style);
    }
    return ElevatedButton(onPressed: onPressed, style: style, child: Text(label, overflow: TextOverflow.ellipsis, maxLines: 1));
  }
}
