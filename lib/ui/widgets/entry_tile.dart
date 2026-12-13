// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/categories.dart';
import '../../data/models.dart';
import '../../data/money.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import 'common.dart';

Color kindColor(BuildContext context, EntryKind k) {
  final p = context.pal;
  return switch (k) {
    EntryKind.spent => p.text, // spending is plain text: red is kept for going over
    EntryKind.received => p.mint,
    EntryKind.moved => p.sky,
  };
}

String kindSign(EntryKind k) => switch (k) {
  EntryKind.spent => '−',
  EntryKind.received => '+',
  EntryKind.moved => '',
};

/// One ledger row: category bubble, name, details, amount. Voided rows are struck through.
class EntryTile extends StatelessWidget {
  const EntryTile({super.key, required this.entry, this.onTap, this.showDate = false, this.highlight = false});
  final Entry entry;
  final VoidCallback? onTap;
  final bool showDate;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final e = entry;
    final cat = categoryNamed(e.category);
    final when = showDate ? DateFormat('d MMM · h:mm a').format(e.at) : DateFormat('h:mm a').format(e.at);
    final amountColor = e.voided ? p.textFaint : (e.kind == EntryKind.spent ? p.text : kindColor(context, e.kind));
    final strike = e.voided ? TextDecoration.lineThrough : null;

    return Pressable(
      onTap: onTap,
      scale: .98,
      child: AnimatedContainer(
        duration: context.motion(600),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: highlight ? p.accent.withValues(alpha: .10) : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Opacity(
          opacity: e.voided ? .55 : 1,
          child: Row(
            children: [
              IconBubble(icon: cat.icon, color: cat.color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            e.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ts(15, 650, p.text).copyWith(decoration: strike),
                          ),
                        ),
                        if (e.important) ...[
                          const SizedBox(width: 5),
                          Icon(Icons.star_rounded, size: 15, color: p.amber),
                        ],
                        if (e.remindAt != null) ...[
                          const SizedBox(width: 4),
                          Icon(Icons.notifications_active_rounded, size: 13, color: p.textDim),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        e.category,
                        if (e.others > 0 && !e.voided) othersLabel(e) else e.method,
                        when,
                        if (e.voided) 'void' else if (e.edited) 'edited',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ts(12.5, 500, p.textDim),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${kindSign(e.kind)}${rupees(e.paise)}',
                style: ts(15.5, 750, amountColor, tabular: true).copyWith(decoration: strike),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Short note on a payment that was partly or fully someone else's ("yours ₹300", "not yours").
String othersLabel(Entry e) {
  if (e.others <= 0) return '';
  if (e.mine <= 0) return e.kind == EntryKind.received ? 'not income' : 'not yours';
  return 'yours ${rupees(e.mine)}';
}
