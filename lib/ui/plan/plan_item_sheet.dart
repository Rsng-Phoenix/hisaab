// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/categories.dart';
import '../../data/models.dart';
import '../../data/money.dart';
import '../../data/plan_icons.dart';
import '../../data/plan_models.dart';
import '../../logic/period.dart';
import '../../logic/plan_math.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../entry/entry_detail.dart';
import '../entry/entry_sheet.dart';
import '../widgets/common.dart';
import '../widgets/entry_tile.dart';
import '../widgets/fields.dart';
import 'aside_tick.dart';
import 'plan_editor.dart';
import '../widgets/effects.dart';

Future<void> showPlanItem(BuildContext context, PlanItem item) => showAppSheet(context, PlanItemSheet(id: item.id));

/// Status line for an upcoming payment, e.g. "Due in 3 days", "Covered till 12 Feb".
(String, Color) planStatus(BuildContext context, AppState s, PlanItem i) {
  final p = context.pal;
  final now = s.now();
  final days = dayOf(i.nextDue).difference(dayOf(now)).inDays;
  if (!i.renews) {
    if (days < 0) return ('Ended ${DateFormat('d MMM').format(i.nextDue)}', p.textFaint);
    if (days <= 7) return ('Ends in $days ${days == 1 ? 'day' : 'days'} · won\'t renew', p.amber);
    return ('Active till ${DateFormat('d MMM y').format(i.nextDue)}', p.mint);
  }
  if (days < 0) return ('Overdue by ${-days} ${-days == 1 ? 'day' : 'days'}', p.coral);
  if (days == 0) return ('Due today', p.amber);
  final slot = s.slotOf(i, s.currentPeriod);
  if (slot.state == DueState.covered) {
    return ('Covered till ${DateFormat('d MMM').format(i.nextDue.subtract(const Duration(days: 1)))}', p.mint);
  }
  if (days <= 7) return ('Due in $days ${days == 1 ? 'day' : 'days'}', p.amber);
  return ('Next on ${DateFormat('d MMM').format(i.nextDue)}', p.textDim);
}

class PlanItemSheet extends StatelessWidget {
  const PlanItemSheet({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final i = s.planById(id);
    if (i == null) return const SizedBox(height: 120);
    final p = context.pal;
    final color = context.pal.soft(Color(i.color));
    final now = s.now();
    final paidEntries = s.entries.where((e) => e.link == i.id).toList();

    final header = Row(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(color: color.withValues(alpha: .16), borderRadius: BorderRadius.circular(22)),
          child: Icon(planIcon(i.icon), color: color, size: 32),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(i.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(20, 800, p.text)),
              Text(
                i.isGoal
                    ? 'Goal · by ${DateFormat('d MMM y').format(i.nextDue)}'
                    : i.isDeposit
                    ? 'Deposit · ${rupees(i.paise)}'
                    : i.renews
                    ? '${rupees(i.paise)} ${i.cycleLabel}'
                    : '${rupees(i.paise)} · prepaid, won\'t renew',
                style: ts(13.5, 600, p.textDim),
              ),
            ],
          ),
        ),
      ],
    );

    if (i.isDeposit) {
      final back = i.refund;
      return SheetScaffold(
        title: '',
        trailing: _Menu(item: i),
        action: PrimaryButton(
          label: 'Got it back',
          icon: Icons.assignment_return_rounded,
          onTap: () => showAppSheet(context, _DepositBackSheet(item: i)),
        ),
        children: [
          header,
          const SizedBox(height: 18),
          Panel(
            child: Column(
              children: [
                _Line('Deposit paid', rupees(i.paise)),
                if (i.keep > 0) _Line('Kept when you leave', '− ${rupees(i.keep)}'),
                const Divider(),
                _Line('Comes back to you', rupees(back), strong: true),
              ],
            ),
          ),
          if (i.note.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 18, color: p.textDim),
                const SizedBox(width: 8),
                Expanded(child: Text(i.note, style: ts(13, 600, p.textDim, height: 1.4))),
              ],
            ),
          ],
          const SizedBox(height: 8),
        ],
      );
    }

    if (i.isGoal) {
      final saved = i.savedFrom(s.entries);
      final per = i.perMonthNeeded(s.entries, now);
      return SheetScaffold(
        title: '',
        trailing: _Menu(item: i),
        action: PrimaryButton(
          label: 'Add money',
          icon: Icons.add_rounded,
          onTap: () async {
            await showEntrySheet(
              context,
              kind: EntryKind.moved,
              preset: Entry(
                gid: '',
                kind: EntryKind.moved,
                paise: 0,
                title: i.name,
                category: 'Goal',
                method: 'Bank',
                at: now,
                createdAt: now,
                link: i.id,
              ),
            );
          },
        ),
        children: [
          header,
          const SizedBox(height: 20),
          Center(
            child: ProgressRing(
              value: i.paise == 0 ? 0 : saved / i.paise,
              color: color,
              size: 150,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${i.paise == 0 ? 0 : (saved * 100 ~/ i.paise).clamp(0, 999)}%', style: ts(30, 800, p.text)),
                  Text('saved', style: ts(12, 600, p.textDim)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Center(child: Text('${rupees(saved)} of ${rupees(i.paise)}', style: ts(16, 750, p.text, tabular: true))),
          const SizedBox(height: 4),
          Center(
            child: Text(
              saved >= i.paise ? 'Goal reached' : 'Put aside ${rupees(per)} a month to make it',
              style: ts(13.5, 650, saved >= i.paise ? p.mint : p.textDim),
            ),
          ),
          const SizedBox(height: 18),
          _Payments(entries: paidEntries, empty: 'No money added yet'),
        ],
      );
    }

    final (statusText, statusColor) = planStatus(context, s, i);
    final ready = s.readyOf(i);
    final share = s.shareNowOf(i);
    final missed = s.missedOf(i);
    // Next six periods: what this item means for each one.
    final periods = <Period>[];
    var per = s.currentPeriod;
    for (var k = 0; k < 6; k++) {
      periods.add(per);
      per = per.shift(1, s.profile.salaryDay);
    }

    return SheetScaffold(
      title: '',
      trailing: _Menu(item: i),
      action: PrimaryButton(
        label: i.renews ? 'Mark paid' : 'Renewed it',
        icon: Icons.check_circle_rounded,
        onTap: () => _markPaid(context, i),
      ),
      children: [
        header,
        const SizedBox(height: 14),
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: .14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(statusText, style: ts(13, 750, statusColor)),
            ),
          ],
        ),
        if (i.usesSpread) ...[
          const SizedBox(height: 16),
          Panel(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    ProgressRing(
                      value: i.paise == 0 ? 0 : ready / i.paise,
                      color: color,
                      size: 56,
                      child: Icon(Icons.savings_rounded, color: color, size: 22),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${rupees(ready)} of ${rupees(i.paise)} really set aside', style: ts(15, 750, p.text)),
                          Text(
                            share > 0
                                ? '${rupees(share)} to set aside this month'
                                : '${rupees(i.monthlyShare(s.profile.salaryDay))} kept aside each month',
                            style: ts(12.5, 600, p.textDim),
                          ),
                          if (missed > 0)
                            Text(
                              '${rupees(missed)} missed earlier, ${s.missedToDue ? 'added to the month it is due' : 'spread over the months left'}',
                              style: ts(12.5, 600, p.amber),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (share > 0) ...[const SizedBox(height: 12), AsideTick(item: i, showMissed: false)],
              ],
            ),
          ),
        ],
        const SizedBox(height: 18),
        Text('Coming months', style: ts(15, 700, p.text)),
        const SizedBox(height: 10),
        for (var k = 0; k < periods.length; k++)
          FadeSlideIn(
            index: k,
            child: _SlotRow(period: periods[k], item: i),
          ),
        const SizedBox(height: 14),
        _Payments(entries: paidEntries, empty: 'Not paid through Hisaab yet'),
      ],
    );
  }

  Future<void> _markPaid(BuildContext context, PlanItem i) async {
    final ok = await showAppSheet<bool>(context, _MarkPaidSheet(item: i));
    if (ok == true && context.mounted) {
      final next = AppScope.read(context).planById(i.id);
      toast(
        context,
        next == null || next.archived
            ? '${i.name} paid'
            : '${i.name} paid · next on ${DateFormat('d MMM').format(next.nextDue)}',
      );
    }
  }
}

class _SlotRow extends StatelessWidget {
  const _SlotRow({required this.period, required this.item});
  final Period period;
  final PlanItem item;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final slot = item
        .projectedFor(period)
        .slot(period, s.now(), s.entries, s.profile.salaryDay, asides: s.asidesOf(item.id), missedToDue: s.missedToDue);
    final (label, color, icon) = switch (slot.state) {
      DueState.covered => ('Covered', p.mint, Icons.verified_rounded),
      DueState.ends => ('Ends', p.amber, Icons.event_busy_rounded),
      DueState.setAside => ('Keep ${rupees(slot.reserve)} aside', p.sky, Icons.savings_rounded),
      DueState.due when slot.paidHere > 0 => ('Paid ${rupees(slot.paidHere)}', p.mint, Icons.check_circle_rounded),
      DueState.due => ('Due ${rupees(item.paise)}', p.amber, Icons.event_rounded),
      DueState.overdue => ('Overdue', p.coral, Icons.error_rounded),
      DueState.none => (item.repeats ? 'Nothing due' : 'Done', p.textFaint, Icons.remove_rounded),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          SizedBox(width: 110, child: Text(period.label, style: ts(13, 650, p.textDim))),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: color.withValues(alpha: slot.state == DueState.none ? .05 : .12),
                borderRadius: BorderRadius.circular(12),
                border: slot.state == DueState.covered ? Border.all(color: color.withValues(alpha: .35)) : null,
              ),
              child: Row(
                children: [
                  Icon(icon, size: 16, color: color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, 700, color)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Payments extends StatelessWidget {
  const _Payments({required this.entries, required this.empty});
  final List<Entry> entries;
  final String empty;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('History', style: ts(15, 700, p.text)),
        const SizedBox(height: 6),
        if (entries.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(empty, style: ts(13, 500, p.textDim)),
          )
        else
          for (final e in entries.take(12))
            EntryTile(entry: e, showDate: true, onTap: () => showEntryDetail(context, e)),
      ],
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu({required this.item});
  final PlanItem item;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Edit',
          onPressed: () => showPlanEditor(context, item: item),
          icon: Icon(Icons.edit_rounded, color: p.text),
        ),
        IconButton(
          tooltip: 'Remove',
          onPressed: () async {
            final ok = await confirm(
              context,
              'Remove ${item.name}?',
              'It stops counting in your plan. Payments already logged stay in the ledger.',
              yes: 'Remove',
              danger: true,
            );
            if (!ok || !context.mounted) return;
            final s = AppScope.read(context);
            await s.archivePlanItem(item);
            if (context.mounted) {
              Navigator.pop(context);
              toast(
                context,
                '${item.name} removed',
                action: 'Undo',
                onAction: () => s.archivePlanItem(item, archived: false),
              );
            }
          },
          icon: Icon(Icons.delete_outline_rounded, color: p.coral),
        ),
      ],
    );
  }
}

class _MarkPaidSheet extends StatefulWidget {
  const _MarkPaidSheet({required this.item});
  final PlanItem item;

  @override
  State<_MarkPaidSheet> createState() => _MarkPaidSheetState();
}

class _MarkPaidSheetState extends State<_MarkPaidSheet> {
  late final TextEditingController _amount = TextEditingController(text: paiseToTyped(widget.item.paise));
  late String _method = AppScope.read(context).usualMethod;
  DateTime _at = DateTime.now();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.item;
    final amount = parsePaise(_amount.text);
    return SheetScaffold(
      title: 'Pay ${i.name}',
      action: PrimaryButton(
        label: 'Mark paid ${amount > 0 ? rupees(amount) : ''}'.trim(),
        icon: Icons.check_rounded,
        onTap: amount <= 0
            ? null
            : () async {
                Haptics.mediumImpact();
                await AppScope.read(context).markPaid(i, paise: amount, method: _method, at: _at);
                if (context.mounted) Navigator.pop(context, true);
              },
      ),
      children: [
        const FieldLabel('Amount paid', top: 4),
        MoneyField(controller: _amount, onChanged: (_) => setState(() {}), big: true),
        const FieldLabel('Paid via'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in methods)
              PillChip(
                dense: true,
                label: m.name,
                icon: m.icon,
                selected: m.name == _method,
                onTap: () => setState(() => _method = m.name),
              ),
          ],
        ),
        const FieldLabel('On'),
        Align(
          alignment: Alignment.centerLeft,
          child: PillChip(
            label: DateFormat('EEE, d MMM y').format(_at),
            icon: Icons.event_rounded,
            selected: true,
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _at,
                firstDate: DateTime(2000),
                lastDate: DateTime.now().add(const Duration(days: 1)),
              );
              if (d != null) {
                setState(() => _at = DateTime(d.year, d.month, d.day, DateTime.now().hour, DateTime.now().minute));
              }
            },
          ),
        ),
        const SizedBox(height: 8),
        Text(
          i.repeats
              ? 'Logged under ${i.category}. Next due moves to ${DateFormat('d MMM y').format(addMonths(i.nextDue, i.cycleMonths))}.'
              : 'Logged under ${i.category}. This one-time payment will be marked done.',
          style: ts(12.5, 500, context.pal.textDim, height: 1.4),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.strong = false});
  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(label, style: ts(strong ? 15 : 14, strong ? 800 : 600, strong ? p.text : p.textDim))),
          Text(value, style: ts(strong ? 17 : 14.5, 800, strong ? p.mint : p.text, tabular: true)),
        ],
      ),
    );
  }
}

class _DepositBackSheet extends StatefulWidget {
  const _DepositBackSheet({required this.item});
  final PlanItem item;

  @override
  State<_DepositBackSheet> createState() => _DepositBackSheetState();
}

class _DepositBackSheetState extends State<_DepositBackSheet> {
  late final TextEditingController _amount = TextEditingController(text: paiseToTyped(widget.item.refund));

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final amount = parsePaise(_amount.text);
    return SheetScaffold(
      title: '${widget.item.name} back',
      action: PrimaryButton(
        label: 'Got ${rupees(amount)} back',
        icon: Icons.check_rounded,
        onTap: () async {
          await AppScope.read(context).depositBack(widget.item, paise: amount);
          if (context.mounted) {
            Navigator.pop(context);
            Navigator.pop(context);
            toast(context, '${widget.item.name}: ${rupees(amount)} back');
          }
        },
      ),
      children: [
        const FieldLabel('Your part that came back', top: 4),
        MoneyField(controller: _amount, onChanged: (_) => setState(() {}), big: true),
        const SizedBox(height: 8),
        Text(
          'Logged as money received. The deposit closes but stays in history.',
          style: ts(12.5, 500, context.pal.textDim),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
