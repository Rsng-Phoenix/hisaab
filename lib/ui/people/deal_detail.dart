// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/categories.dart';
import '../../data/money.dart';
import '../../data/people_models.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'avatar.dart';
import 'deal_sheet.dart';

/// What a deal means for you, in words: "You lent ₹500", "Ravi paid you ₹300"...
(String, Color) dealEffect(BuildContext context, AppState s, Deal d, {String? viewer}) {
  final p = context.pal;
  if (d.voided) return ('void', p.textFaint);
  if (d.kind == DealKind.settle) {
    final to = d.shares.keys.first;
    if (d.payer == me) return ('You paid ${s.nameOf(to)} ${rupees(d.total)}', p.text);
    if (to == me) return ('${s.nameOf(d.payer)} paid you ${rupees(d.total)}', p.mint);
    return ('${s.nameOf(d.payer)} paid ${s.nameOf(to)} ${rupees(d.total)}', p.textDim);
  }
  if (viewer != null && viewer != me) {
    final theyOwe = d.owes(viewer, me), iOwe = d.owes(me, viewer);
    if (theyOwe > 0) return ('they owe you ${rupees(theyOwe)}', p.mint);
    if (iOwe > 0) return ('you owe them ${rupees(iOwe)}', p.coral);
  }
  final delta = d.myDelta;
  if (delta > 0) return ('you lent ${rupees(delta)}', p.mint);
  if (delta < 0) return ('you borrowed ${rupees(-delta)}', p.coral);
  if (!d.involvesMe) return ('${s.nameOf(d.payer)} paid', p.textDim);
  return ('no balance', p.textFaint);
}

class DealTile extends StatelessWidget {
  const DealTile({super.key, required this.deal, this.viewer, this.showGroup = true});
  final Deal deal;
  final String? viewer;
  final bool showGroup;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final d = deal;
    final (effect, color) = dealEffect(context, s, d, viewer: viewer);
    final g = d.groupId == null ? null : s.groupById(d.groupId!);
    final icon = d.kind == DealKind.settle ? Icons.handshake_rounded : categoryNamed(d.category).icon;
    final iconColor = d.kind == DealKind.settle ? p.mint : categoryNamed(d.category).color;
    return Pressable(
      scale: .98,
      onTap: () => showDealDetail(context, d),
      child: Opacity(
        opacity: d.voided ? .5 : 1,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              IconBubble(icon: icon, color: iconColor),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ts(15, 650, p.text).copyWith(decoration: d.voided ? TextDecoration.lineThrough : null),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        DateFormat('d MMM').format(d.at),
                        if (showGroup && g != null) g.name,
                        if (d.kind == DealKind.split) '${s.nameOf(d.payer)} paid ${rupees(d.total)}',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ts(12.5, 500, p.textDim),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Text(effect, textAlign: TextAlign.end, maxLines: 2, style: ts(12.5, 750, color)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showDealDetail(BuildContext context, Deal d) => showAppSheet(context, _DealDetail(gid: d.gid));

class _DealDetail extends StatelessWidget {
  const _DealDetail({required this.gid});
  final String gid;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final d = s.dealByGid(gid);
    if (d == null) return const SizedBox(height: 120);
    final p = context.pal;
    final settle = d.kind == DealKind.settle;
    final loan = !settle && d.shares.length == 1 && !d.shares.containsKey(d.payer);

    return SheetScaffold(
      title: d.title,
      trailing: IconButton(
        tooltip: d.voided ? 'Restore' : 'Void',
        icon: Icon(d.voided ? Icons.restore_rounded : Icons.block_rounded, color: d.voided ? p.mint : p.coral),
        onPressed: () async {
          if (!d.voided &&
              !await confirm(
                context,
                'Void this?',
                'It stops counting in balances but stays in the ledger, crossed out.',
                yes: 'Void',
                danger: true,
              )) {
            return;
          }
          await s.setDealVoid(d, !d.voided);
        },
      ),
      action: d.voided
          ? null
          : PrimaryButton(
              label: 'Edit',
              icon: Icons.edit_rounded,
              onTap: () => showDealSheet(
                context,
                mode: settle
                    ? DealMode.settle
                    : (loan ? (d.payer == me ? DealMode.lend : DealMode.borrow) : DealMode.expense),
                editing: d,
              ),
            ),
      children: [
        Text(
          rupees(d.total),
          style: ts(
            36,
            800,
            d.voided ? p.textFaint : p.text,
            tabular: true,
          ).copyWith(decoration: d.voided ? TextDecoration.lineThrough : null),
        ),
        Text(
          '${DateFormat('EEE, d MMM y').format(d.at)} · paid by ${s.nameOf(d.payer)}',
          style: ts(13, 600, p.textDim),
        ),
        const SizedBox(height: 16),
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(
            children: [
              for (final e in d.shares.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      PersonAvatar(id: e.key, size: 32),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          settle
                              ? 'Received by ${s.nameOf(e.key)}'
                              : (e.key == d.payer ? '${s.nameOf(e.key)} (paid)' : s.nameOf(e.key)),
                          style: ts(14, 650, p.text),
                        ),
                      ),
                      Text(rupees(e.value), style: ts(14, 750, p.text, tabular: true)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FutureBuilder<List<Deal>>(
          key: ValueKey(d.rev),
          future: s.dealHistory(d.gid),
          builder: (context, snap) {
            final h = snap.data ?? const <Deal>[];
            if (h.length <= 1) return Text('Version 1 · never edited', style: ts(12.5, 500, p.textFaint));
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('History · ${h.length} versions', style: ts(14, 700, p.text)),
                const SizedBox(height: 6),
                for (final v in h.reversed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      'Rev ${v.rev} · ${DateFormat('d MMM, h:mm a').format(v.createdAt)} · ${rupees(v.total)}${v.voided ? ' · void' : ''}',
                      style: ts(12.5, 600, p.textDim),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
