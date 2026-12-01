import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import '../../theme/app_theme.dart';

/// Draws an unDraw-style SVG from `assets/illustrations/`, recoloured at
/// runtime to the current theme: the artwork's purple (`#6c63ff`) becomes
/// the app's primary colour, and in dark mode its light greys / dark
/// outlines are swapped for slate tones that stay visible on the dark page.
///
/// Used by [EmptyState] and the onboarding pages. If the asset can't be
/// loaded the space is simply left empty.
class ThemedSvg extends StatefulWidget {
  const ThemedSvg({super.key, required this.asset, required this.height});
  final String asset;
  final double height;

  @override
  State<ThemedSvg> createState() => _ThemedSvgState();

  static String _hex(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  /// unDraw exports use a fixed palette; map it onto the app's.
  /// (Static and public so it can be unit-tested without a widget tree.)
  static String recolor(String svg, MeridianColors c) {
    var out = svg.replaceAll('"#6c63ff"', '"${_hex(c.primary)}"');
    if (c.isDark) {
      // Colours an SVG doesn't use are simply ignored.
      const darkMap = {
        '#e6e6e6': '#334155',
        '#dfdfe0': '#334155',
        '#d6d6e3': '#334155',
        '#cfcce0': '#334155',
        '#ccc': '#475569',
        '#cacaca': '#475569',
        '#b6b3c5': '#475569',
        '#fff': '#1E293B',
        '#f2f2f2': '#2A3648',
        '#2f2e41': '#475569',
        '#3f3d56': '#3B4A63',
        '#36344e': '#64748B',
        '#484662': '#7C8BA3',
        '#484565': '#7C8BA3',
        '#090814': '#64748B',
      };
      darkMap.forEach((from, to) {
        out = out.replaceAll('"$from"', '"$to"');
      });
    }
    return out;
  }
}

class _ThemedSvgState extends State<ThemedSvg> {
  // Raw SVG text per asset, shared by every instance.
  static final Map<String, Future<String>> _cache = {};

  late Future<String> _raw;

  @override
  void initState() {
    super.initState();
    _raw = _cache.putIfAbsent(
        widget.asset, () => rootBundle.loadString(widget.asset));
  }

  @override
  void didUpdateWidget(covariant ThemedSvg old) {
    super.didUpdateWidget(old);
    if (old.asset != widget.asset) {
      _raw = _cache.putIfAbsent(
          widget.asset, () => rootBundle.loadString(widget.asset));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    return SizedBox(
      height: widget.height,
      child: FutureBuilder<String>(
        future: _raw,
        builder: (context, snap) {
          if (!snap.hasData) return const SizedBox.shrink();
          return SvgPicture.string(
            ThemedSvg.recolor(snap.data!, c),
            height: widget.height,
            fit: BoxFit.contain,
            // Decorative; the title next to it carries the meaning.
            excludeFromSemantics: true,
          );
        },
      ),
    );
  }
}
