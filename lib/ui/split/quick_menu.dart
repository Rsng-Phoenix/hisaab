// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// What the big + can do. Pops with one of these.
enum QuickAction { add, split, settle, group, shots, qr }

/// The big +: everything you can add, in one tidy sheet. "Add a payment" is first and largest, so
/// the most common job is still one tap away.
Future<QuickAction?> showQuickMenu(BuildContext context) => showAppSheet<QuickAction>(context, const _QuickMenu());

class _QuickMenu extends StatelessWidget {
  const _QuickMenu();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SheetScaffold(
      title: 'Add',
      children: [
        _Big(
          icon: Icons.edit_note_rounded,
          label: 'Add a payment',
          sub: 'Spent or received, by hand',
          onTap: () => Navigator.pop(context, QuickAction.add),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: _Tile(Icons.call_split_rounded, 'Split a bill', p.accent, QuickAction.split)),
            const SizedBox(width: 10),
            Expanded(child: _Tile(Icons.handshake_rounded, 'Settle up', p.mint, QuickAction.settle)),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: _Tile(Icons.group_add_rounded, 'New group', p.violet, QuickAction.group)),
            const SizedBox(width: 10),
            Expanded(child: _Tile(Icons.document_scanner_rounded, 'Read screenshots', p.sky, QuickAction.shots)),
          ],
        ),
        const SizedBox(height: 10),
        _Tile(Icons.qr_code_2_rounded, 'My UPI QR', p.amber, QuickAction.qr, wide: true),
        const SizedBox(height: 6),
      ],
    );
  }
}

class _Big extends StatelessWidget {
  const _Big({required this.icon, required this.label, required this.sub, required this.onTap});
  final IconData icon;
  final String label, sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(20)),
        child: Row(
          children: [
            Icon(icon, color: p.onAccent, size: 28),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: ts(16.5, 800, p.onAccent)),
                  Text(sub, style: ts(12.5, 600, p.onAccent.withValues(alpha: .75))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.icon, this.label, this.color, this.value, {this.wide = false});
  final IconData icon;
  final String label;
  final Color color;
  final QuickAction value;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final children = [
      Icon(icon, color: p.soft(color), size: 24),
      SizedBox(width: wide ? 12 : 0, height: wide ? 0 : 8),
      Flexible(
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, 700, p.text)),
      ),
    ];
    return Pressable(
      onTap: () => Navigator.pop(context, value),
      child: Container(
        height: wide ? 56 : 86,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(18)),
        child: wide
            ? Row(children: children)
            : Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: children),
      ),
    );
  }
}
