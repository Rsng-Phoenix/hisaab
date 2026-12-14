// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/money.dart';
import '../../data/split.dart';
import '../../state/app_state.dart';
import '../../state/splits.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'settle_sheet.dart';
import 'split_screen.dart';

/// One bill or payment in a history list. Tap to edit; deleted ones are struck through and can be
/// brought back. [viewer]: whose side the line shows ("you lent ₹250" / "Ravi lent you ₹250").
class HistoryTile extends StatelessWidget {
  const HistoryTile({super.key, required this.item, this.viewer = me});
  final Object item;
  final String viewer;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final bill = item is Bill ? item as Bill : null;
    final pay = item is Pay ? item as Pay : null;
    final deleted = bill?.deleted ?? pay!.deleted;
    final at = bill?.at ?? pay!.at;
    final String title, sub;
    final String right;
    final Color tone;
    final IconData icon;
    if (bill != null) {
      title = bill.title;
      icon = Icons.receipt_long_rounded;
      final mine = bill.shareOf(me);
      sub = '${s.nameOf(bill.payer)} paid ${rupees(bill.paise)}${bill.group == null ? '' : ' · ${s.groupById(bill.group)?.name ?? ''}'}';
      if (bill.payer == me) {
        final lent = bill.paise - mine;
        right = lent > 0 ? 'you lent ${rupees(lent)}' : 'just you';
        tone = p.mint;
      } else if (mine > 0) {
        right = 'you owe ${rupees(mine)}';
        tone = p.amber;
      } else {
        right = 'not involved';
        tone = p.textFaint;
      }
    } else {
      final x = pay!;
      icon = x.via == PayVia.cash ? Icons.payments_rounded : Icons.swap_horiz_rounded;
      title = '${s.nameOf(x.from)} paid ${s.nameOf(x.to)}';
      sub = [
        x.kind == PayKind.settle ? x.via.label : x.kind.label,
        if (x.note.isNotEmpty) x.note,
        if (x.group != null) s.groupById(x.group)?.name ?? '',
      ].where((t) => t.isNotEmpty).join(' · ');
      right = rupees(x.paise);
      tone = x.to == me ? p.mint : (x.from == me ? p.amber : p.textDim);
    }
    return Opacity(
      opacity: deleted ? .5 : 1,
      child: Pressable(
        scale: .98,
        onTap: () => _open(context, s),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            children: [
              SizedBox(
                width: 40,
                child: Column(
                  children: [
                    Text(DateFormat('MMM').format(at).toUpperCase(), style: ts(10.5, 700, p.textDim)),
                    Text('${at.day}', style: ts(17, 800, p.text)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconBubble(icon: icon, color: tone, size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ts(14.5, 650, p.text).copyWith(decoration: deleted ? TextDecoration.lineThrough : null),
                    ),
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, 550, p.textDim)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(deleted ? 'deleted' : right, style: ts(12.5, 700, deleted ? p.textFaint : tone, tabular: true)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context, AppState s) async {
    final bill = item is Bill ? item as Bill : null;
    final pay = item is Pay ? item as Pay : null;
    final deleted = bill?.deleted ?? pay!.deleted;
    if (deleted) {
      final ok = await confirm(context, 'Bring it back?', 'It counts again in everyone\'s balances.', yes: 'Bring back');
      if (!ok) return;
      bill != null ? await s.restoreBill(bill.id) : await s.restorePay(pay!.id);
      return;
    }
    final action = await showAppSheet<String>(
      context,
      SheetScaffold(
        title: bill?.title ?? 'Payment',
        children: [
          _Choice(icon: Icons.edit_rounded, label: 'Edit', value: 'edit'),
          _Choice(icon: Icons.delete_outline_rounded, label: 'Delete', value: 'delete', danger: true),
        ],
      ),
    );
    if (action == null || !context.mounted) return;
    if (action == 'edit') {
      bill != null ? await openSplit(context, bill: bill) : await showSettleUp(context, pay: pay);
      return;
    }
    bill != null ? await s.deleteBill(bill.id) : await s.deletePay(pay!.id);
    if (context.mounted) {
      toast(
        context,
        'Deleted',
        action: 'Undo',
        onAction: () => bill != null ? s.restoreBill(bill.id) : s.restorePay(pay!.id),
      );
    }
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.icon, required this.label, required this.value, this.danger = false});
  final IconData icon;
  final String label;
  final String value;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = danger ? p.coral : p.text;
    return Pressable(
      onTap: () => Navigator.pop(context, value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Icon(icon, color: c),
            const SizedBox(width: 14),
            Text(label, style: ts(15.5, 650, c)),
          ],
        ),
      ),
    );
  }
}
