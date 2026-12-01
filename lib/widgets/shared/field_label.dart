import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

class FieldLabel extends StatelessWidget {
  final String text;
  final MeridianColors c;
  final EdgeInsets? margin;

  const FieldLabel(this.text, {super.key, required this.c, this.margin});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin ?? const EdgeInsets.only(bottom: 6),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11.5,
          color: c.textFaint,
          letterSpacing: 0.6,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

/// The app's standard text-field look. With [error] the field gets a red box
/// (border stays red even while focused) and a faint red fill, so the field
/// that needs fixing is obvious at a glance; show the message yourself, next
/// to the field.
InputDecoration mrdInputDecoration(MeridianColors c,
    {String? hint, bool error = false}) {
  final border = error ? c.danger : c.border;
  final focus = error ? c.danger : c.primary;
  final width = error ? 1.8 : 1.0;
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: c.textFaint, fontSize: 13.5),
    filled: true,
    fillColor: error
        ? Color.alphaBlend(c.danger.withValues(alpha: 0.08), c.surface)
        : c.surface,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: border, width: width),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: border, width: width),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: focus, width: 1.8),
    ),
  );
}
