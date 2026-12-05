// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

Future<void> shareText(String text, {String? subject}) =>
    SharePlus.instance.share(ShareParams(text: text, subject: subject));

/// Captures a widget behind [key] as a PNG and shares it (with the text as a caption).
Future<void> shareCapture(GlobalKey key, String text) async {
  final boundary = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
  if (boundary == null) return shareText(text);
  final image = await boundary.toImage(pixelRatio: 3);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  if (bytes == null) return shareText(text);
  await SharePlus.instance.share(
    ShareParams(
      text: text,
      files: [XFile.fromData(bytes.buffer.asUint8List(), mimeType: 'image/png', name: 'hisaab.png')],
      fileNameOverrides: const ['hisaab.png'],
    ),
  );
}
