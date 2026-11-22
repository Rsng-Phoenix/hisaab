// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import '../../data/money.dart';
import '../../data/plan_icons.dart';
import '../../data/plan_models.dart';
import '../../logic/plan_math.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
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
    final committed = s.picture(period).committed;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 130),
      children: [
        FadeSlideIn(
          child: Panel(
            gradient: LinearGradient(
              colors: [p.surface2, p.surface],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            child: Row(
              children: [
                IconBubble(icon: Icons.event_repeat_rounded, color: p.amber, size: 48),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Set aside this period', style: ts(13, 650, p.textDim)),
                      CountUpMoney(committed, style: ts(24, 800, p.text, tabular: true)),
                      Text(
                        items.isEmpty
                            ? 'Add bills and things you pay every few months'
                            : 'for ${items.length} upcoming ${items.length == 1 ? 'payment' : 'payments'}',
                        style: ts(12.5, 600, p.textDim),
                      ),
                    ],
                  ),
                ),
              ],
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
        for (var k = 0; k < items.length; k++)
          FadeSlideIn(
            key: ValueKey(items[k].id),
            index: k + 1,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PlanCard(item: items[k]),
            ),
          ),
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

class PlanCard extends StatelessWidget {
  const PlanCard({super.key, required this.item, this.compact = false});
  final PlanItem item;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final i = item;
    final color = Color(i.color);
    final (status, statusColor) = planStatus(context, s, i);
    final ready = i.readyBy(s.now(), s.profile.salaryDay);
    final icon = Icon(planIcon(i.icon), color: color, size: 22);

    return Pressable(
      scale: .98,
      onTap: () => showPlanItem(context, i),
      child: Panel(
        padding: const EdgeInsets.all(14),
        child: Row(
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
                      '${rupees(i.monthlyShare(s.profile.salaryDay))}/month · ${rupees(ready)} ready',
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
          border: Border.all(color: p.mint.withValues(alpha: .5), width: 1.4),
          color: p.mint.withValues(alpha: .06),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_rounded, color: p.mint),
            const SizedBox(width: 8),
            Text(label, style: ts(15, 750, p.mint)),
          ],
        ),
      ),
    );
  }
}
