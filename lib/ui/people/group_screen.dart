// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/money.dart';
import '../../data/people_models.dart';
import '../../data/plan_icons.dart';
import '../../logic/people_math.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'avatar.dart';
import 'deal_detail.dart';
import 'deal_sheet.dart';
import 'people_editors.dart';
import 'share.dart';

/// A group: who gets back, who needs to pay (and to whom), every shared expense.
class GroupScreen extends StatefulWidget {
  const GroupScreen({super.key, required this.id});
  final String id;

  @override
  State<GroupScreen> createState() => _GroupScreenState();
}

class _GroupScreenState extends State<GroupScreen> {
  bool _simplify = true;
  String? _open;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final g = s.groupById(widget.id);
    if (g == null) return const Scaffold();
    final deals = s.dealsInGroup(g.id);
    final live = deals.where((d) => !d.voided).toList();
    final net = netPositions(live);
    final transfers = _simplify ? simplify(net) : pairwise(live);
    final spent = live.where((d) => d.kind == DealKind.split).fold<int>(0, (a, d) => a + d.total);
    final getters = g.everyone.where((x) => (net[x] ?? 0) > 0).toList()..sort((a, b) => net[b]!.compareTo(net[a]!));
    final payers = g.everyone.where((x) => (net[x] ?? 0) < 0).toList()..sort((a, b) => net[a]!.compareTo(net[b]!));
    final settled = g.everyone.where((x) => (net[x] ?? 0) == 0).toList();
    final color = Color(g.color);

    Widget member(String id, bool getsBack) {
      final amount = (net[id] ?? 0).abs();
      final lines = transfers.where((t) => getsBack ? t.to == id : t.from == id).toList();
      final open = _open == id;
      return AnimatedContainer(
        duration: context.motion(240),
        decoration: BoxDecoration(
          color: open ? p.violet.withValues(alpha: .10) : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          children: [
            Pressable(
              scale: .99,
              onTap: () => setState(() => _open = open ? null : id),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    PersonAvatar(id: id, size: 42),
                    const SizedBox(width: 12),
                    Expanded(child: Text(s.nameOf(id), style: ts(15, 700, p.text))),
                    Text(rupees(amount), style: ts(15.5, 800, getsBack ? p.mint : p.coral, tabular: true)),
                    AnimatedRotation(
                      turns: open ? .5 : 0,
                      duration: context.motion(220),
                      child: Icon(Icons.expand_more_rounded, color: p.textDim),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: context.motion(240),
              curve: Curves.easeOutCubic,
              child: !open
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(32, 0, 12, 10),
                      child: Column(
                        children: [
                          for (final t in lines)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: [
                                  Container(width: 14, height: 1.5, color: p.line),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text.rich(
                                      TextSpan(
                                        style: ts(13, 600, p.textDim),
                                        children: [
                                          TextSpan(text: s.nameOf(t.from), style: ts(13, 750, p.text)),
                                          TextSpan(text: t.from == me ? ' pay ' : ' pays '),
                                          TextSpan(text: rupees(t.paise), style: ts(13, 800, p.coral)),
                                          const TextSpan(text: ' to '),
                                          TextSpan(text: s.nameOf(t.to), style: ts(13, 750, p.text)),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Pressable(
                                    onTap: () => showDealSheet(
                                      context,
                                      mode: DealMode.settle,
                                      groupId: g.id,
                                      from: t.from,
                                      to: t.to,
                                      amount: t.paise,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: p.mint.withValues(alpha: .14),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text('Settle', style: ts(12, 750, p.mint)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      );
    }

    Widget section(String title, IconData icon, Color c, List<String> ids, bool getsBack) => Panel(
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                Icon(icon, size: 18, color: c),
                const SizedBox(width: 10),
                Text(title, style: ts(14, 750, p.text)),
              ],
            ),
          ),
          const SizedBox(height: 4),
          for (final id in ids) member(id, getsBack),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: color.withValues(alpha: .16), borderRadius: BorderRadius.circular(12)),
              child: Icon(planIcon(g.icon), size: 19, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(17, 800, p.text)),
                  Text('${g.everyone.length} members · ${rupees(spent)} spent', style: ts(12, 600, p.textDim)),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Share in the group chat',
            icon: Icon(Icons.ios_share_rounded, color: p.sky),
            onPressed: () => shareText(groupSummary(s, g, simplified: _simplify), subject: g.name),
          ),
          IconButton(
            tooltip: 'Edit group',
            icon: const Icon(Icons.edit_rounded),
            onPressed: () => showGroupEditor(context, group: g),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
        children: [
          FadeSlideIn(
            child: SwitchRow(
              title: 'Simplify balances',
              sub: _simplify
                  ? 'Fewest payments to settle everyone (${transfers.length})'
                  : 'Shows each person-to-person debt (${transfers.length})',
              value: _simplify,
              onChanged: (v) {
                HapticFeedback.selectionClick();
                setState(() => _simplify = v);
              },
            ),
          ),
          const SizedBox(height: 12),
          if (getters.isEmpty && payers.isEmpty)
            FadeSlideIn(
              index: 1,
              child: EmptyState(
                icon: IconBubble(icon: Icons.verified_rounded, color: p.mint, size: 60),
                title: live.isEmpty ? 'No expenses yet' : 'Everyone is settled up',
                body: live.isEmpty ? 'Add the first shared bill below.' : 'Nobody owes anybody in ${g.name}.',
              ),
            ),
          if (getters.isNotEmpty)
            FadeSlideIn(
              index: 1,
              child: section('People who will get back', Icons.south_west_rounded, p.mint, getters, true),
            ),
          if (payers.isNotEmpty) ...[
            const SizedBox(height: 12),
            FadeSlideIn(
              index: 2,
              child: section('People who need to pay', Icons.north_east_rounded, p.coral, payers, false),
            ),
          ],
          if (settled.isNotEmpty && (getters.isNotEmpty || payers.isNotEmpty)) ...[
            const SizedBox(height: 10),
            Text('Settled: ${settled.map(s.nameOf).join(', ')}', style: ts(12.5, 600, p.textFaint)),
          ],
          const SizedBox(height: 16),
          FadeSlideIn(
            index: 3,
            child: PrimaryButton(
              label: 'Add shared expense',
              icon: Icons.add_rounded,
              onTap: () => showDealSheet(context, mode: DealMode.expense, groupId: g.id),
            ),
          ),
          const SizedBox(height: 18),
          SectionTitle('Expenses · ${deals.length}'),
          for (var i = 0; i < deals.length; i++)
            FadeSlideIn(
              key: ValueKey(deals[i].gid),
              index: i + 4,
              child: DealTile(deal: deals[i], showGroup: false),
            ),
        ],
      ),
    );
  }
}
