// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/categories.dart';
import '../../data/models.dart';
import '../../data/money.dart';
import '../../logic/breakdown.dart';
import '../../logic/plan_math.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../breakdown/breakdown_view.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// The monthly plan: money in -> bills & set-asides -> savings -> free to spend -> per day.
class BudgetTab extends StatefulWidget {
  const BudgetTab({super.key});

  @override
  State<BudgetTab> createState() => _BudgetTabState();
}

class _BudgetTabState extends State<BudgetTab> {
  double? _dragSave; // paise while the slider is being dragged

  /// Type the exact amount to save this month (up to what is left after bills).
  Future<void> _typeSave(int room, int current) async {
    final s = AppScope.read(context);
    // The dialog owns its text box, so it is cleaned up only after it has fully closed.
    final typed = await showDialog<int>(
      context: context,
      builder: (_) => _SaveAmountDialog(room: room, current: current),
    );
    if (typed == null) return;
    final v = typed.clamp(0, room);
    await s.saveMoneyPlan(s.plan.copyWith(saveTarget: v));
    if (mounted && typed > room) toast(context, 'Capped at ${rupees(room)}, what is left after bills');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final period = s.currentPeriod;
    final pic = s.picture(period);
    final room = (pic.moneyIn - pic.committed).clamp(0, 1 << 40);
    final save = (_dragSave?.round() ?? s.plan.saveTarget).clamp(0, room);
    final free = pic.moneyIn - pic.committed - (pic.saved > save ? pic.saved : save) - pic.withPeople - pic.deposits;
    // Same numbers as Home: what is left after spending so far, and that spread over the days left.
    final left = free - pic.spent;
    final perDay = pic.daysLeft <= 0 ? 0 : (left < 0 ? 0 : left ~/ pic.daysLeft);
    final budgets = s.budgets(period);
    final parts = s.breakdown(period, saveTarget: save);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 130),
      children: [
        FadeSlideIn(
          child: Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('This month\'s plan', style: ts(15, 700, p.text)),
                const SizedBox(height: 12),
                // Each line opens to show what is inside it (same lists as Home and Activity).
                for (final line in Line.values)
                  if (line == Line.moneyIn || line == Line.committed || line == Line.savings || parts.total(line) != 0)
                    ExpandableLine(
                      line: line,
                      total: parts.total(line),
                      signed: true,
                      child: BreakdownGroups(breakdown: parts, line: line),
                    ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Divider(color: p.line),
                ),
                Row(
                  children: [
                    Expanded(child: Text(left < 0 ? 'Over by' : 'Left to spend', style: ts(15, 750, p.text))),
                    CountUpMoney(left.abs(), ms: 400, style: ts(20, 800, left < 0 ? p.coral : p.text, tabular: true)),
                  ],
                ),
                const SizedBox(height: 2),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    pic.daysLeft > 0 ? '≈ ${rupees(perDay ~/ 100 * 100)} a day for ${pic.daysLeft} days' : '',
                    style: ts(12.5, 650, p.mint),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        FadeSlideIn(
          index: 1,
          child: Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Spend or save what\'s left', style: ts(15, 700, p.text)),
                const SizedBox(height: 4),
                Text(
                  'After bills you have ${rupees(room)} this month. Slide to choose how much of it to save.',
                  style: ts(12.5, 500, p.textDim),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _Pill(label: 'Spend', value: room - save, color: p.coral),
                    ),
                    const SizedBox(width: 10),
                    // Tap to type an exact amount; the slider moves in ₹500 steps.
                    Expanded(
                      child: Pressable(
                        onTap: room == 0 ? null : () => _typeSave(room, save),
                        child: _Pill(label: 'Save ✎', value: save, color: p.sky),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: p.sky,
                    inactiveTrackColor: p.coral.withValues(alpha: .35),
                    thumbColor: p.text,
                    overlayColor: p.sky.withValues(alpha: .12),
                    trackHeight: 6,
                  ),
                  child: Slider(
                    value: room == 0 ? 0 : save.toDouble(),
                    max: room == 0 ? 1 : room.toDouble(),
                    divisions: room >= 50000 ? (room ~/ 50000).clamp(1, 400) : null,
                    onChanged: room == 0
                        ? null
                        : (v) {
                            HapticFeedback.selectionClick();
                            setState(() => _dragSave = v);
                          },
                    onChangeEnd: (v) async {
                      await s.saveMoneyPlan(s.plan.copyWith(saveTarget: v.round() ~/ 100 * 100));
                      if (mounted) setState(() => _dragSave = null);
                    },
                  ),
                ),
                SwitchRow(
                  title: 'Roll unspent money into tomorrow',
                  sub: 'Spend less today and tomorrow\'s safe-to-spend goes up',
                  value: s.plan.rollover,
                  onChanged: (v) => s.saveMoneyPlan(s.plan.copyWith(rollover: v)),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        FadeSlideIn(
          index: 2,
          child: SectionTitle('Category limits', action: 'Add', onAction: () => _editBudget(context, null)),
        ),
        if (budgets.isEmpty)
          FadeSlideIn(
            index: 3,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                'Set a limit for any category (Food ₹6,000…) and Hisaab warns you at 80%.',
                style: ts(13, 500, p.textDim, height: 1.4),
              ),
            ),
          ),
        for (var k = 0; k < budgets.length; k++)
          FadeSlideIn(
            key: ValueKey(budgets[k].category),
            index: k + 3,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _BudgetRow(b: budgets[k], onTap: () => _editBudget(context, budgets[k])),
            ),
          ),
      ],
    );
  }

  Future<void> _editBudget(BuildContext context, BudgetStatus? existing) async {
    await showAppSheet(context, _BudgetEditor(existing: existing));
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.value, required this.color});
  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: ts(12, 700, color)),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(rupees(value), style: ts(18, 800, p.text, tabular: true)),
          ),
        ],
      ),
    );
  }
}

class _BudgetRow extends StatelessWidget {
  const _BudgetRow({required this.b, required this.onTap});
  final BudgetStatus b;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = categoryNamed(b.category);
    final color = b.ratio >= 1 ? p.coral : (b.ratio >= .8 ? p.amber : c.color);
    return Pressable(
      scale: .98,
      onTap: onTap,
      child: Panel(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                IconBubble(icon: c.icon, color: c.color, size: 36),
                const SizedBox(width: 12),
                Expanded(child: Text(b.category, style: ts(14.5, 700, p.text))),
                Text('${rupees(b.spent)} / ${rupees(b.limit)}', style: ts(13, 700, p.text, tabular: true)),
              ],
            ),
            const SizedBox(height: 10),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: b.ratio.clamp(0, 1)),
              duration: context.motion(800),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: v, minHeight: 7, backgroundColor: p.surface2, color: color),
              ),
            ),
            if (b.ratio >= .8) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  b.ratio >= 1
                      ? 'Over by ${rupees(b.spent - b.limit)}'
                      : '${(b.ratio * 100).round()}% used · ${rupees(b.limit - b.spent)} left',
                  style: ts(12, 700, color),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BudgetEditor extends StatefulWidget {
  const _BudgetEditor({this.existing});
  final BudgetStatus? existing;

  @override
  State<_BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends State<_BudgetEditor> {
  late String _cat = widget.existing?.category ?? 'Food';
  late final TextEditingController _amount = TextEditingController(
    text: widget.existing == null ? '' : paiseToTyped(widget.existing!.limit),
  );

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final amount = parsePaise(_amount.text);
    final p = context.pal;
    return SheetScaffold(
      title: widget.existing == null ? 'New category limit' : '${widget.existing!.category} limit',
      trailing: widget.existing == null
          ? null
          : IconButton(
              tooltip: 'Remove limit',
              icon: Icon(Icons.delete_outline_rounded, color: p.coral),
              onPressed: () async {
                final m = Map.of(s.plan.budgets)..remove(widget.existing!.category);
                await s.saveMoneyPlan(s.plan.copyWith(budgets: m));
                if (context.mounted) Navigator.pop(context);
              },
            ),
      action: PrimaryButton(
        label: 'Save limit',
        icon: Icons.check_rounded,
        onTap: amount <= 0
            ? null
            : () async {
                final m = Map.of(s.plan.budgets);
                if (widget.existing != null) m.remove(widget.existing!.category);
                m[_cat] = amount;
                await s.saveMoneyPlan(s.plan.copyWith(budgets: m));
                if (context.mounted) Navigator.pop(context);
              },
      ),
      children: [
        if (widget.existing == null) ...[
          const FieldLabel('Category', top: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in categoriesFor(EntryKind.spent))
                PillChip(
                  dense: true,
                  label: c.name,
                  icon: c.icon,
                  color: c.color,
                  selected: c.name == _cat,
                  onTap: () => setState(() => _cat = c.name),
                ),
            ],
          ),
        ],
        const FieldLabel('Limit per month'),
        MoneyField(controller: _amount, onChanged: (_) => setState(() {}), big: true),
        const SizedBox(height: 10),
        Builder(
          builder: (context) {
            final avg = _avgSpend(s, _cat);
            return Text(
              avg > 0 ? 'You usually spend about ${rupees(avg)} a month on $_cat.' : 'No $_cat spending logged yet.',
              style: ts(12.5, 500, p.textDim),
            );
          },
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  /// Average of the last 3 periods' spending in a category (helps pick a realistic limit).
  int _avgSpend(AppState s, String cat) {
    var total = 0;
    var per = s.currentPeriod.shift(-1, s.profile.salaryDay);
    for (var k = 0; k < 3; k++) {
      total += s.entries
          .where((e) => !e.voided && e.kind == EntryKind.spent && e.category == cat && per.contains(e.at))
          .fold<int>(0, (a, e) => a + e.paise);
      per = per.shift(-1, s.profile.salaryDay);
    }
    return ceilRupee(total ~/ 3);
  }
}

class _SaveAmountDialog extends StatefulWidget {
  const _SaveAmountDialog({required this.room, required this.current});
  final int room;
  final int current;

  @override
  State<_SaveAmountDialog> createState() => _SaveAmountDialogState();
}

class _SaveAmountDialogState extends State<_SaveAmountDialog> {
  late final _c = TextEditingController(text: widget.current > 0 ? paiseToTyped(widget.current) : '');

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Save this month'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MoneyField(controller: _c, hint: 'Up to ${rupees(widget.room)}'),
        const SizedBox(height: 8),
        Text('Up to ${rupees(widget.room)} (what is left after bills).', style: ts(12.5, 600, context.pal.textDim)),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      TextButton(onPressed: () => Navigator.pop(context, parsePaise(_c.text)), child: const Text('Save')),
    ],
  );
}
