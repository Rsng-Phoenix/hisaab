// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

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
import 'upcoming_tab.dart';

/// Savings goals: a target, a date, money moved towards it.
class GoalsTab extends StatelessWidget {
  const GoalsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final goals = s.activeGoals;
    final now = s.now();
    final totalPerMonth = goals.fold<int>(0, (a, g) => a + g.perMonthNeeded(s.entries, now));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 130),
      children: [
        if (goals.isNotEmpty)
          FadeSlideIn(
            child: Panel(
              child: Row(
                children: [
                  IconBubble(icon: Icons.flag_rounded, color: p.violet, size: 48),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('To stay on track', style: ts(13, 650, p.textDim)),
                        Text('${rupees(totalPerMonth)} a month', style: ts(22, 800, p.text, tabular: true)),
                        Text(
                          s.plan.saveTarget >= totalPerMonth
                              ? 'Your savings plan covers it'
                              : 'Your savings plan is ${rupees(totalPerMonth - s.plan.saveTarget)} short',
                          style: ts(12.5, 650, s.plan.saveTarget >= totalPerMonth ? p.mint : p.amber),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (goals.isEmpty)
          FadeSlideIn(
            child: EmptyState(
              icon: IconBubble(icon: Icons.flag_rounded, color: p.violet, size: 64),
              title: 'Save for something',
              body:
                  'New phone, a trip, an emergency fund. Set a target and a date — Hisaab tells you how much to put aside each month.',
            ),
          ),
        const SizedBox(height: 14),
        for (var k = 0; k < goals.length; k++)
          FadeSlideIn(
            key: ValueKey(goals[k].id),
            index: k + 1,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _GoalCard(goal: goals[k]),
            ),
          ),
        FadeSlideIn(
          index: goals.length + 1,
          child: AddButton(
            label: 'Add goal',
            onTap: () => showPlanEditor(context, type: PlanType.goal),
          ),
        ),
        const SizedBox(height: 22),
        FadeSlideIn(index: goals.length + 2, child: const SectionTitle('Deposits · money that comes back')),
        for (var k = 0; k < s.activeDeposits.length; k++)
          FadeSlideIn(
            key: ValueKey(s.activeDeposits[k].id),
            index: goals.length + 3 + k,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _DepositCard(item: s.activeDeposits[k]),
            ),
          ),
        if (s.activeDeposits.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Text(
              'Coming back to you: ${rupees(s.activeDeposits.fold<int>(0, (a, d) => a + d.myRefund))}',
              style: ts(13, 700, p.mint),
            ),
          ),
        FadeSlideIn(
          index: goals.length + 4 + s.activeDeposits.length,
          child: AddButton(
            label: 'Add deposit',
            onTap: () => showPlanEditor(context, type: PlanType.deposit),
          ),
        ),
      ],
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.goal});
  final PlanItem goal;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final g = goal;
    final color = Color(g.color);
    final saved = g.savedFrom(s.entries);
    final ratio = g.paise == 0 ? 0.0 : saved / g.paise;
    return Pressable(
      scale: .98,
      onTap: () => showPlanItem(context, g),
      child: Panel(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            ProgressRing(
              value: ratio,
              color: color,
              size: 58,
              child: Icon(planIcon(g.icon), color: color, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15.5, 750, p.text)),
                  const SizedBox(height: 2),
                  Text('${rupees(saved)} of ${rupees(g.paise)}', style: ts(13, 650, p.text, tabular: true)),
                  Text(
                    ratio >= 1
                        ? 'Reached'
                        : '${rupees(g.perMonthNeeded(s.entries, s.now()))}/month · by ${DateFormat('MMM y').format(g.nextDue)}',
                    style: ts(12, 600, ratio >= 1 ? p.mint : p.textDim),
                  ),
                ],
              ),
            ),
            Text('${(ratio * 100).clamp(0, 999).round()}%', style: ts(17, 800, color)),
          ],
        ),
      ),
    );
  }
}

class _DepositCard extends StatelessWidget {
  const _DepositCard({required this.item});
  final PlanItem item;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final i = item;
    final color = Color(i.color);
    return Pressable(
      scale: .98,
      onTap: () => showPlanItem(context, i),
      child: Panel(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: color.withValues(alpha: .16), borderRadius: BorderRadius.circular(16)),
              child: Icon(planIcon(i.icon), color: color),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(i.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, 700, p.text)),
                  Text(
                    [
                      'Paid ${rupees(i.paise)}',
                      if (i.keep > 0) '${rupees(i.keep)} kept',
                      if (i.shared) '${i.splitWith.length + 1} people',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(12.5, 600, p.textDim),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(rupees(i.myRefund), style: ts(15, 800, p.mint, tabular: true)),
                Text('back to you', style: ts(11.5, 600, p.textFaint)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
