// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/money.dart';
import '../../logic/split_reader.dart';
import '../../state/app_state.dart';
import '../../state/splits.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// Owes me > Update from screenshots: pick split-app screenshots (PhonePe group balance summary and
/// similar), the phone reads their text on the device, you tick what to apply. The app's copies of
/// the pictures are deleted as soon as they are read; your originals stay in your gallery.
Future<void> importSplitScreenshots(BuildContext context) async {
  final List<XFile> picked;
  try {
    picked = await ImagePicker().pickMultiImage(imageQuality: 100);
  } catch (_) {
    if (context.mounted) toast(context, 'Could not open your pictures');
    return;
  }
  if (picked.isEmpty || !context.mounted) return;

  final lines = <String>[];
  final reader = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    for (final f in picked) {
      final text = await reader.processImage(InputImage.fromFilePath(f.path));
      for (final b in text.blocks) {
        for (final l in b.lines) {
          lines.add(l.text);
        }
      }
    }
  } catch (_) {
    // Read what we could; an unreadable picture just adds nothing.
  } finally {
    await reader.close();
    for (final f in picked) {
      try {
        await File(f.path).delete();
      } catch (_) {} // already gone
    }
  }
  if (!context.mounted) return;
  final found = readSplitLines(lines);
  if (found.isEmpty) {
    toast(context, 'No "you owe / you get back" lines found in those pictures');
    return;
  }
  await showAppSheet<void>(context, _SplitPreview(found: found, pictures: picked.length));
}

class _SplitPreview extends StatefulWidget {
  const _SplitPreview({required this.found, required this.pictures});
  final List<SplitBalance> found;
  final int pictures;

  @override
  State<_SplitPreview> createState() => _SplitPreviewState();
}

class _SplitPreviewState extends State<_SplitPreview> {
  late final _on = List<bool>.filled(widget.found.length, true);

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final p = context.pal;
    final rows = s.splitPreview(widget.found);
    final picked = [
      for (var i = 0; i < rows.length; i++)
        if (_on[i]) rows[i].found,
    ];
    return SheetScaffold(
      title: 'From your screenshots',
      action: PrimaryButton(
        label: picked.isEmpty ? 'Apply' : 'Apply ${picked.length}',
        onTap: picked.isEmpty
            ? null
            : () async {
                final n = await s.applySplit(picked, source: 'screenshot');
                if (context.mounted) {
                  Navigator.pop(context);
                  toast(context, n == 0 ? 'Already up to date' : 'Updated $n ${n == 1 ? 'person' : 'people'}');
                }
              },
      ),
      children: [
        Text(
          'Read on your phone from ${widget.pictures} ${widget.pictures == 1 ? 'picture' : 'pictures'} '
          '(the app\'s copies are already deleted). Only what involves you is shown. Applying sets each '
          'person to these amounts, so doing it again never adds twice.',
          style: ts(13, 550, p.textDim, height: 1.4),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < rows.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Pressable(
              scale: .98,
              onTap: () => setState(() => _on[i] = !_on[i]),
              child: AnimatedContainer(
                duration: context.motion(220),
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                decoration: BoxDecoration(
                  color: _on[i] ? p.accentSoft : p.surface2,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(rows[i].found.name, style: ts(15, 750, p.text)),
                          Text(
                            [
                              rows[i].found.theyOweYou ? 'Owes you' : 'You owe them',
                              if (rows[i].person == null)
                                'new'
                              else if (rows[i].person!.name != rows[i].found.name)
                                'as ${rows[i].person!.name}',
                              if (rows[i].person != null) _was(rows[i].person!.owesYou, rows[i].person!.youOwe - rows[i].person!.theirs),
                            ].join(' · '),
                            style: ts(12.5, 550, p.textDim),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      rupees(rows[i].found.paise),
                      style: ts(16, 800, rows[i].found.theyOweYou ? p.mint : p.amber, tabular: true),
                    ),
                    const SizedBox(width: 10),
                    Icon(
                      _on[i] ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                      color: _on[i] ? p.accent : p.textFaint,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _was(int owesYou, int youOwe) => owesYou == 0 && youOwe == 0
      ? 'was nothing'
      : 'was ${[if (owesYou > 0) 'owes ${rupees(owesYou)}', if (youOwe > 0) 'you owe ${rupees(youOwe)}'].join(', ')}';
}
