// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/money.dart';
import '../../data/plan_icons.dart';
import '../../data/plan_models.dart';
import '../../logic/breakdown.dart';
import '../../logic/plan_math.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../breakdown/breakdown_view.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'aside_tick.dart';
import 'plan_editor.dart';
import 'plan_item_sheet.dart';

/// Upcoming payments: bills, subscriptions and things you save up for.
class UpcomingTab extends StatelessWidget {
  const UpcomingTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final items = s.activePayments..sort((a, b) => a.nextDue.compareTo(b.nextDue));
    final period = s.currentPeriod;
    final split = s.commitmentsSplit(period);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 130),
      children: [
        FadeSlideIn(
          // Tap to see which bills and set-asides make up this amount.
          child: Pressable(
            scale: .98,
            onTap: () => showMonthBreakdown(context, period, open: Line.committed),
            child: Panel(
              child: Row(
                children: [
                  Expanded(
                    child: _Half(
                      label: 'Paid this month',
                      paise: split.paid,
                      sub: split.paid > 0 ? 'from this month\'s money' : 'nothing yet',
                      color: p.mint,
                    ),
                  ),
                  Container(width: 1, height: 54, color: p.line, margin: const EdgeInsets.symmetric(horizontal: 14)),
                  Expanded(
                    child: _Half(
                      label: 'Setting aside',
                      paise: split.aside,
                      sub: items.isEmpty
                          ? 'add bills you pay later'
                          : 'for ${split.asideCount} later ${split.asideCount == 1 ? 'bill' : 'bills'}',
                      color: p.amber,
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: p.textFaint),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        if (items.isEmpty)
          FadeSlideIn(
            index: 1,
            child: EmptyState(
              icon: IconBubble(icon: Icons.wifi_rounded, color: p.sky, size: 64),
              title: 'Nothing planned yet',
              body:
                  'WiFi every 3 months, bike servicing, a game skin twice a year — add them here and Hisaab keeps money aside so they never surprise you.',
            ),
          ),
        // Sections: each shared group, then yours, then family responsibilities.
        for (final sec in _sections(s, items)) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
            child: Row(
              children: [
                Icon(sec.icon, size: 17, color: sec.color),
                const SizedBox(width: 8),
                Expanded(child: Text(sec.title, style: ts(14, 750, p.text))),
                Text('${rupees(sec.mine)} this month', style: ts(12, 650, p.textDim)),
              ],
            ),
          ),
          for (var k = 0; k < sec.items.length; k++)
            FadeSlideIn(
              key: ValueKey(sec.items[k].id),
              index: k + 1,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PlanCard(item: sec.items[k]),
              ),
            ),
          const SizedBox(height: 6),
        ],
        const SizedBox(height: 4),
        FadeSlideIn(
          index: items.length + 2,
          child: AddButton(
            label: 'Add upcoming payment',
            onTap: () => showPlanEditor(context, type: PlanType.payment),
          ),
        ),
      ],
    );
  }
}

/// One half of the top card: a small coloured label, the amount, one line under it.
class _Half extends StatelessWidget {
  const _Half({required this.label, required this.paise, required this.sub, required this.color});
  final String label, sub;
  final int paise;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: ts(12.5, 700, color)),
        FittedBox(child: CountUpMoney(paise, style: ts(22, 800, p.text, tabular: true))),
        Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, 600, p.textDim)),
      ],
    );
  }
}

class PlanCard extends StatelessWidget {
  const PlanCard({super.key, required this.item, this.compact = false});
  final PlanItem item;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final i = item;
    final color = context.pal.soft(Color(i.color));
    final (status, statusColor) = planStatus(context, s, i);
    final ready = s.readyOf(i);
    final icon = Icon(planIcon(i.icon), color: color, size: 22);

    return Pressable(
      scale: .98,
      onTap: () => showPlanItem(context, i),
      child: Panel(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                i.usesSpread
                    ? ProgressRing(value: i.paise == 0 ? 0 : ready / i.paise, color: color, size: 48, child: icon)
                    : Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: .16),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: icon,
                      ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(i.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, 700, p.text)),
                      const SizedBox(height: 2),
                      Text(status, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12.5, 650, statusColor)),
                      if (!compact && i.usesSpread)
                        Text(
                          _savingLine(s, i, ready),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(12, 500, p.textDim),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(rupees(i.paise), style: ts(15, 750, p.text, tabular: true)),
                    Text(i.cycleLabel, style: ts(11.5, 600, p.textFaint)),
                  ],
                ),
              ],
            ),
            if (!compact && s.shareNowOf(i) > 0) ...[const SizedBox(height: 10), AsideTick(item: i)],
          ],
        ),
      ),
    );
  }
}

class AddButton extends StatelessWidget {
  const AddButton({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Pressable(
      onTap: onTap,
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.accent.withValues(alpha: .5), width: 1.4),
          color: p.accent.withValues(alpha: .06),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_rounded, color: p.accent),
            const SizedBox(width: 8),
            Text(label, style: ts(15, 750, p.accent)),
          ],
        ),
      ),
    );
  }
}

class _Section {
  _Section(this.title, this.icon, this.color, this.items, this.mine);
  final String title;
  final IconData icon;
  final Color color;
  final List<PlanItem> items;
  final int mine; // your set-aside / due this period
}

List<_Section> _sections(AppState s, List<PlanItem> items) {
  final per = s.currentPeriod;
  int mine(List<PlanItem> xs) => xs.fold(0, (a, i) => a + s.slotOf(i, per).reserve);
  final out = <_Section>[];
  final family = <PlanItem>[];
  final mineList = <PlanItem>[];
  for (final i in items) {
    if (i.category == 'Family') {
      family.add(i);
    } else {
      mineList.add(i);
    }
  }
  if (mineList.isNotEmpty) {
    out.add(_Section('Mine', Icons.person_rounded, const Color(0xFF3BE3A6), mineList, mine(mineList)));
  }
  if (family.isNotEmpty) {
    out.add(_Section('Family', Icons.family_restroom_rounded, const Color(0xFFF2B880), family, mine(family)));
  }
  return out;
}

/// "₹213/month · ₹0 ready" (missed months already spread in), or, right after a payment,
/// when saving for the next one begins.
String _savingLine(AppState s, PlanItem i, int ready) {
  final salaryDay = s.profile.salaryDay;
  final now = s.now();
  final share = s.shareNowOf(i);
  final perMonth = '${rupees(share > 0 ? share : i.monthlyShare(salaryDay))}/month';
  final starts = i.savingStarts(salaryDay);
  if (!starts.isAfter(now)) return '$perMonth · ${rupees(ready)} ready';
  final d = DateFormat('d MMM');
  final paid = i.lastPaid;
  return '${paid == null ? '' : 'Paid ${d.format(paid)} · '}$perMonth from ${d.format(starts)}';
}
