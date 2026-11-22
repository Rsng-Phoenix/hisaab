// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/categories.dart';
import '../../data/money.dart';
import '../../logic/breakdown.dart';
import '../../logic/period.dart';
import '../../logic/plan_math.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../entry/entry_detail.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// Name, icon and colour of a line, the same on Home, Activity and Plan.
(String, IconData, Color) lineStyle(BuildContext context, Line line, int total) {
  final p = context.pal;
  return switch (line) {
    Line.moneyIn => ('Money in', Icons.south_west_rounded, p.mint),
    Line.committed => ('Bills & set-asides', Icons.event_repeat_rounded, p.amber),
    Line.savings => ('Savings', Icons.savings_rounded, p.sky),
    Line.people => (total >= 0 ? 'For people' : 'Others paid', Icons.people_alt_rounded, p.violet),
    Line.deposits => ('Deposit', Icons.key_rounded, p.violet),
    Line.spent => ('Spent', Icons.shopping_bag_rounded, p.coral),
  };
}

/// Every line of [period] with what is inside it; [open] starts expanded.
Future<void> showMonthBreakdown(BuildContext context, Period period, {Line? open}) =>
    showAppSheet(context, _BreakdownSheet(period: period, open: open));

class _BreakdownSheet extends StatelessWidget {
  const _BreakdownSheet({required this.period, this.open});
  final Period period;
  final Line? open;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final b = s.breakdown(period);
    final pic = s.picture(period);
    final lines = [
      for (final l in Line.values)
        if (b.of(l).isNotEmpty) l,
    ];
    return SheetScaffold(
      title: 'Where it went',
      children: [
        Text(period.label, style: ts(13, 650, p.textDim)),
        const SizedBox(height: 12),
        for (var i = 0; i < lines.length; i++)
          FadeSlideIn(
            index: i,
            child: ExpandableLine(
              line: lines[i],
              total: b.total(lines[i]),
              initiallyOpen: lines[i] == open,
              card: true,
              child: BreakdownGroups(breakdown: b, line: lines[i]),
            ),
          ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: (pic.left < 0 ? p.coral : p.mint).withValues(alpha: .10),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Expanded(child: Text(pic.left < 0 ? 'Over by' : 'Left to spend', style: ts(15, 750, p.text))),
              Text(rupees(pic.left.abs()), style: ts(17, 800, pic.left < 0 ? p.coral : p.mint, tabular: true)),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// A line of the month's sum that opens to show what is inside it.
class ExpandableLine extends StatefulWidget {
  const ExpandableLine({
    super.key,
    required this.line,
    required this.total,
    required this.child,
    this.initiallyOpen = false,
    this.card = false,
    this.signed = false,
  });
  final Line line;
  final int total;
  final Widget child;
  final bool initiallyOpen;

  /// Drawn as its own card (sheet) instead of a plain row (Plan > Budget).
  final bool card;

  /// Shows money going out as "− ₹X" (Plan > Budget reads as a sum).
  final bool signed;

  @override
  State<ExpandableLine> createState() => _ExpandableLineState();
}

class _ExpandableLineState extends State<ExpandableLine> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (label, icon, color) = lineStyle(context, widget.line, widget.total);
    final out = widget.line != Line.moneyIn;
    final amount = widget.signed && out
        ? (widget.total < 0 ? '+ ${rupees(-widget.total)}' : '− ${rupees(widget.total)}')
        : rupees(widget.total.abs());
    final header = Pressable(
      scale: .99,
      onTap: () => setState(() => _open = !_open),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: widget.card ? 2 : 5),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 10),
            Expanded(child: Text(label, style: ts(14, widget.card ? 700 : 600, widget.card ? p.text : p.textDim))),
            Text(amount, style: ts(14.5, 700, out ? p.text : p.mint, tabular: true)),
            const SizedBox(width: 4),
            AnimatedRotation(
              turns: _open ? .5 : 0,
              duration: context.motion(220),
              child: Icon(Icons.expand_more_rounded, size: 20, color: p.textFaint),
            ),
          ],
        ),
      ),
    );
    final body = AnimatedSize(
      duration: context.motion(240),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: _open
          ? Padding(padding: const EdgeInsets.only(top: 6, bottom: 4), child: widget.child)
          : const SizedBox(width: double.infinity),
    );
    final column = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [header, body]);
    if (!widget.card) return column;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(16)),
      child: column,
    );
  }
}

/// The groups inside one line: spending by category, plan items one by one, the rest by name.
class BreakdownGroups extends StatelessWidget {
  const BreakdownGroups({super.key, required this.breakdown, required this.line});
  final Breakdown breakdown;
  final Line line;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final groups = breakdown.groups(line);
    if (groups.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text('Nothing here this month.', style: ts(12.5, 600, p.textFaint)),
      );
    }
    return Column(
      children: [for (final g in groups) _GroupTile(group: g, line: line)],
    );
  }
}

class _GroupTile extends StatefulWidget {
  const _GroupTile({required this.group, required this.line});
  final PartGroup group;
  final Line line;

  @override
  State<_GroupTile> createState() => _GroupTileState();
}

class _GroupTileState extends State<_GroupTile> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final g = widget.group;
    final many = g.parts.length > 1;
    final cat = widget.line == Line.spent ? categoryNamed(g.label) : null;
    final sub = many ? '${g.parts.length} entries' : _note(g.first, AppScope.of(context).now());
    final dim = g.total == 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Pressable(
          scale: .99,
          onTap: many
              ? () => setState(() => _open = !_open)
              : (g.first.entryGid == null ? null : () => _openEntry(context, g.first.entryGid!)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 6, 0, 6),
            child: Row(
              children: [
                if (cat != null) ...[Icon(cat.icon, size: 15, color: cat.color), const SizedBox(width: 8)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        g.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ts(13.5, 650, dim ? p.textDim : p.text),
                      ),
                      if (sub.isNotEmpty) Text(sub, style: ts(11.5, 600, p.textFaint)),
                    ],
                  ),
                ),
                Text(_amount(g.total, widget.line), style: ts(13.5, 700, dim ? p.textFaint : p.text, tabular: true)),
                SizedBox(
                  width: 22,
                  child: many
                      ? AnimatedRotation(
                          turns: _open ? .5 : 0,
                          duration: context.motion(200),
                          child: Icon(Icons.expand_more_rounded, size: 18, color: p.textFaint),
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: context.motion(220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _open && many
              ? Column(
                  children: [
                    for (final x in g.parts)
                      Pressable(
                        scale: .99,
                        onTap: x.entryGid == null ? null : () => _openEntry(context, x.entryGid!),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(52, 4, 22, 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${_day.format(x.at)} · ${x.title}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: ts(12.5, 600, p.textDim),
                                ),
                              ),
                              Text(_amount(x.paise, widget.line), style: ts(12.5, 650, p.textDim, tabular: true)),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 4),
                  ],
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  void _openEntry(BuildContext context, String gid) {
    final s = AppScope.read(context);
    final e = s.entries.where((e) => e.gid == gid).firstOrNull;
    if (e != null) showEntryDetail(context, e);
  }
}

final _day = DateFormat('d MMM');

/// People can go both ways: money you put in for others (+) or others put in for you (−).
String _amount(int v, Line line) {
  if (line == Line.people && v < 0) return '− ${rupees(-v)}';
  return rupees(v.abs());
}

/// One line under a single item: when it happened, or what a plan item means this month.
String _note(Part x, DateTime now) {
  final due = x.due;
  if (due == null) {
    if (x.title == AppState.monthlyIncomeLabel || x.title == AppState.plannedSavingLabel) return '';
    return _day.format(x.at);
  }
  final next = x.nextDue == null ? '' : _day.format(x.nextDue!);
  return switch (due) {
    DueState.setAside => 'Setting aside for $next',
    DueState.due => x.paidHere > 0 ? 'Paid ${rupees(x.paidHere)} this month' : 'Due $next',
    DueState.overdue => 'Overdue since $next',
    DueState.covered => 'Paid ahead · next on $next',
    DueState.ends => 'Ends $next',
    DueState.none => 'Nothing this month · next on $next',
  };
}
