// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import '../../data/split.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';

/// Round initial for a person ("You" gets the accent). The colour comes from the name, so the same
/// person always looks the same.
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.id, required this.name, this.size = 40});
  final String id;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final palette = [p.sky, p.violet, p.amber, p.mint, p.coral];
    final c = id == me ? p.accent : palette[name.toLowerCase().codeUnits.fold(0, (a, b) => a + b) % palette.length];
    final letter = id == me ? 'You' : (name.trim().isEmpty ? '?' : name.trim().substring(0, 1).toUpperCase());
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.withValues(alpha: .18), shape: BoxShape.circle),
      child: Text(letter, style: ts(id == me ? size * .3 : size * .42, 800, c)),
    );
  }
}
