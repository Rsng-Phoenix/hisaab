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
import '../plan/upcoming_tab.dart' show AddButton;
import '../qr/qr_screen.dart';
import '../widgets/common.dart';
import 'avatar.dart';
import 'deal_sheet.dart';
import 'group_screen.dart';
import 'people_editors.dart';
import 'person_screen.dart';

/// People: everyone you have money with, and your groups.
class PeopleScreen extends StatefulWidget {
  const PeopleScreen({super.key});

  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
            child: Row(
              children: [
                Expanded(child: Text('People', style: ts(26, 800, p.text))),
                IconButton(
                  tooltip: 'My UPI QR',
                  onPressed: () => showUpiQr(context),
                  icon: Icon(Icons.qr_code_2_rounded, color: p.text),
                ),
                Pressable(
                  onTap: () => showDealSheet(context, mode: DealMode.expense),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: p.mint.withValues(alpha: .14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.call_split_rounded, size: 18, color: p.mint),
                        const SizedBox(width: 6),
                        Text('Split', style: ts(13.5, 750, p.mint)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _Summary(get: s.youGet, owe: s.youOwe),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: PillChip(
                    label: 'People',
                    icon: Icons.person_rounded,
                    selected: _tab == 0,
                    onTap: () => setState(() => _tab = 0),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: PillChip(
                    label: 'Groups',
                    icon: Icons.groups_rounded,
                    selected: _tab == 1,
                    onTap: () => setState(() => _tab = 1),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: context.motion(260),
              child: _tab == 0 ? const _PeopleList(key: ValueKey('p')) : const _GroupList(key: ValueKey('g')),
            ),
          ),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.get, required this.owe});
  final int get;
  final int owe;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget half(String label, int v, Color c, IconData icon) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: c.withValues(alpha: .10), borderRadius: BorderRadius.circular(20)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: c),
                const SizedBox(width: 6),
                Text(label, style: ts(12.5, 700, c)),
              ],
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: CountUpMoney(v, style: ts(22, 800, p.text, tabular: true)),
            ),
          ],
        ),
      ),
    );
    return FadeSlideIn(
      child: Row(
        children: [
          half('You\'ll get', get, p.mint, Icons.south_west_rounded),
          const SizedBox(width: 10),
          half('You owe', owe, p.coral, Icons.north_east_rounded),
        ],
      ),
    );
  }
}

/// "owes you ₹6,000" / "you owe ₹800" / "settled up"
(String, Color) balanceLabel(BuildContext context, int b) {
  final p = context.pal;
  if (b > 0) return ('owes you ${rupees(b)}', p.mint);
  if (b < 0) return ('you owe ${rupees(-b)}', p.coral);
  return ('settled up', p.textFaint);
}

class _PeopleList extends StatelessWidget {
  const _PeopleList({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final list = s.activePeople.toList()..sort((a, b) => s.balanceOf(b.id).abs().compareTo(s.balanceOf(a.id).abs()));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 130),
      children: [
        if (list.isEmpty)
          FadeSlideIn(
            child: EmptyState(
              icon: IconBubble(icon: Icons.people_alt_rounded, color: p.sky, size: 64),
              title: 'No one here yet',
              body: 'Add friends, flatmates or family to track money you lend, borrow and split.',
            ),
          ),
        for (var i = 0; i < list.length; i++)
          FadeSlideIn(
            key: ValueKey(list[i].id),
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _PersonRow(person: list[i]),
            ),
          ),
        const SizedBox(height: 4),
        FadeSlideIn(
          index: list.length + 1,
          child: AddButton(label: 'Add person', onTap: () => showPersonEditor(context)),
        ),
      ],
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.person});
  final Person person;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final b = s.balanceOf(person.id);
    final (label, color) = balanceLabel(context, b);
    return Pressable(
      scale: .98,
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PersonScreen(id: person.id))),
      child: Panel(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Hero(
              tag: 'person-${person.id}',
              child: PersonAvatar(id: person.id, size: 46),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(person.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15.5, 700, p.text)),
                  Text(label, style: ts(13, 650, color)),
                ],
              ),
            ),
            if (b != 0)
              Text(rupees(b.abs()), style: ts(16, 800, color, tabular: true))
            else
              Icon(Icons.check_circle_rounded, size: 20, color: p.textFaint),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, color: p.textFaint),
          ],
        ),
      ),
    );
  }
}

class _GroupList extends StatelessWidget {
  const _GroupList({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final list = s.activeGroups;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 130),
      children: [
        if (list.isEmpty)
          FadeSlideIn(
            child: EmptyState(
              icon: IconBubble(icon: Icons.groups_rounded, color: p.violet, size: 64),
              title: 'No groups yet',
              body: 'Flat, trip or office lunch — add shared bills once and see who owes whom inside the group.',
            ),
          ),
        for (var i = 0; i < list.length; i++)
          FadeSlideIn(
            key: ValueKey(list[i].id),
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _GroupCard(group: list[i]),
            ),
          ),
        const SizedBox(height: 4),
        FadeSlideIn(
          index: list.length + 1,
          child: AddButton(
            label: 'New group',
            onTap: () async {
              HapticFeedback.selectionClick();
              await showGroupEditor(context);
            },
          ),
        ),
      ],
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group});
  final Group group;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final g = group;
    final color = Color(g.color);
    final mine = netPositions(s.dealsInGroup(g.id))[me] ?? 0;
    final (label, lc) = mine == 0
        ? ('You are settled up', p.textFaint)
        : (mine > 0 ? ('You get back ${rupees(mine)}', p.mint) : ('You need to pay ${rupees(-mine)}', p.coral));
    return Pressable(
      scale: .98,
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => GroupScreen(id: g.id))),
      child: Panel(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(color: color.withValues(alpha: .16), borderRadius: BorderRadius.circular(16)),
              child: Icon(planIcon(g.icon), color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15.5, 750, p.text)),
                  const SizedBox(height: 2),
                  Text(label, style: ts(13, 650, lc)),
                  const SizedBox(height: 6),
                  AvatarStack(ids: g.everyone, size: 24, max: 5),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: p.textFaint),
          ],
        ),
      ),
    );
  }
}
