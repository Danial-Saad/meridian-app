import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:gal/gal.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Turning the on-screen victory card into a PNG, saving it and sharing it.
class VictoryCardExport {
  VictoryCardExport._();

  /// The picture inside the `RepaintBoundary` that carries [key], as PNG bytes.
  /// With the card's logical size of 360 wide, [pixelRatio] 3 gives the 1080 px
  /// width stories use. Null when the card is not on screen.
  static Future<Uint8List?> capture(GlobalKey key, {double pixelRatio = 3}) async {
    final boundary = key.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary) return null;
    // Right after a change the boundary may not be painted yet (debug builds
    // refuse to capture it then). The getter only exists in debug builds.
    if (kDebugMode && boundary.debugNeedsPaint) {
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    final image = await boundary.toImage(pixelRatio: pixelRatio);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data?.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  /// Saves the picture where the person can find it. On a phone that is the
  /// photo gallery (album "Meridian") and the result is null; on a computer it
  /// is a file in Downloads and the result is its path. Throws when it fails.
  static Future<String?> saveToDevice(Uint8List png) async {
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      await Gal.putImageBytes(png, album: 'Meridian');
      return null;
    }
    final dir =
        await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, _fileName()));
    await file.writeAsBytes(png, flush: true);
    return file.path;
  }

  /// Opens the system share sheet (Instagram, WhatsApp, X, Telegram...) with
  /// the picture attached.
  static Future<void> share(Uint8List png, {required String text}) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, _fileName()));
    await file.writeAsBytes(png, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'image/png')],
        text: text,
      ),
    );
  }

  static String _fileName() =>
      'meridian_victory_${DateTime.now().millisecondsSinceEpoch}.png';
}
