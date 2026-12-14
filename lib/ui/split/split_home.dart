// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import '../../data/money.dart';
import '../../data/split.dart';
import '../../state/app_state.dart';
import '../../state/splits.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'avatar.dart';
import 'group_editor.dart';
import 'history_tile.dart';
import 'settle_sheet.dart';
import 'split_import.dart';
import 'split_screen.dart';

/// The Split tab: what you get back and owe in total, your groups, and everyone you split with.
class SplitHome extends StatelessWidget {
  const SplitHome({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final people = s.personBalances;
    final open = people.where((x) => !x.settled).toList();
    final done = people.where((x) => x.settled).toList();
    final groups = s.groups;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 0, 14),
            child: Row(
              children: [
                Expanded(child: Text('Split', style: ts(26, 800, p.text))),
                IconButton(
                  tooltip: 'More',
                  icon: Icon(Icons.more_horiz_rounded, color: p.textDim),
                  onPressed: () => _more(context),
                ),
              ],
            ),
          ),
          Row(
            children: [
              Expanded(child: _Total(label: 'You get back', paise: s.owedTotal, color: p.mint)),
              const SizedBox(width: 10),
              Expanded(child: _Total(label: 'You owe', paise: s.youOweTotal, color: p.amber)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: PrimaryButton(icon: Icons.call_split_rounded, label: 'Split a bill', onTap: () => openSplit(context)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PrimaryButton(
                  icon: Icons.handshake_rounded,
                  label: 'Settle up',
                  color: p.mint,
                  onTap: () => showSettleUp(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          SectionTitle('Groups', action: 'New', onAction: () => editGroup(context)),
          if (groups.isEmpty)
            Panel(
              child: Text(
                'Make a group for people you split with often (house, trip). Each group keeps its own who-pays-whom.',
                style: ts(13.5, 550, p.textDim, height: 1.4),
              ),
            ),
          for (final g in groups)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _GroupCard(group: g),
            ),
          const SizedBox(height: 14),
          if (people.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: EmptyState(
                icon: Icon(Icons.call_split_rounded, size: 44, color: p.accent),
                title: 'Nothing split yet',
                body: 'Tap Split on a bank popup, or Split a bill here. Only your share counts as your spending.',
              ),
            ),
          if (open.isNotEmpty) ...[
            const SectionTitle('People'),
            Panel(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(children: [for (final x in open) _PersonRow(b: x)]),
            ),
          ],
          if (done.isNotEmpty) ...[
            const SizedBox(height: 14),
            const SectionTitle('Settled'),
            Panel(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(children: [for (final x in done) _PersonRow(b: x)]),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _more(BuildContext context) async {
    final p = context.pal;
    final pick = await showAppSheet<String>(
      context,
      SheetScaffold(
        title: 'More',
        children: [
          _MenuRow(Icons.group_add_rounded, 'New group', 'House, trip, office lunch', 'group', p.accent),
          _MenuRow(Icons.document_scanner_rounded, 'Update from screenshots', 'Read a PhonePe / GPay balance screen', 'shots', p.sky),
        ],
      ),
    );
    if (pick == null || !context.mounted) return;
    switch (pick) {
      case 'group':
        await editGroup(context);
      case 'shots':
        await importSplitScreenshots(context);
    }
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.label, required this.paise, required this.color});
  final String label;
  final int paise;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: ts(12.5, 700, color)),
          const SizedBox(height: 4),
          FittedBox(child: Text(rupees(paise), style: ts(22, 800, p.text, tabular: true))),
        ],
      ),
    );
  }
}

/// One menu choice: icon, title, one line of help. Pops with [value].
class _MenuRow extends StatelessWidget {
  const _MenuRow(this.icon, this.label, this.sub, this.value, this.color);
  final IconData icon;
  final String label, sub, value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Pressable(
      onTap: () => Navigator.pop(context, value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            IconBubble(icon: icon, color: color),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: ts(15, 700, p.text)),
                  Text(sub, style: ts(12.5, 550, p.textDim)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "owes you ₹250" / "you owe ₹200" / "settled", coloured.
(String, Color) _status(BuildContext context, int owesYou, int youOwe) {
  final p = context.pal;
  if (owesYou > 0) return ('owes you ${rupees(owesYou)}', p.mint);
  if (youOwe > 0) return ('you owe ${rupees(youOwe)}', p.amber);
  return ('settled', p.textFaint);
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.b});
  final PersonBalance b;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (label, color) = _status(context, b.owesYou, b.youOwe);
    return Pressable(
      scale: .98,
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PersonPage(id: b.id))),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Avatar(id: b.id, name: b.name),
            const SizedBox(width: 12),
            Expanded(child: Text(b.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, 650, p.text))),
            Text(label, style: ts(13.5, 700, color, tabular: true)),
            Icon(Icons.chevron_right_rounded, color: p.textFaint),
          ],
        ),
      ),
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
    final net = s.balances(group: group.id).net[me] ?? 0;
    final (label, color) = _status(context, net > 0 ? net : 0, net < 0 ? -net : 0);
    return Pressable(
      scale: .98,
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => GroupPage(id: group.id))),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: Row(
          children: [
            IconBubble(icon: Icons.groups_rounded, color: p.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(group.name, style: ts(15.5, 700, p.text)),
                  Text('${group.members.length} people', style: ts(12.5, 550, p.textDim)),
                ],
              ),
            ),
            Text(label == 'settled' ? 'all settled' : (net > 0 ? 'you get ${rupees(net)}' : label), style: ts(13.5, 700, color)),
            Icon(Icons.chevron_right_rounded, color: p.textFaint),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- one person

/// You and one person: the balance, how it is made up, and every bill and payment.
class PersonPage extends StatelessWidget {
  const PersonPage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    if (s.personById(id) == null) return const Scaffold();
    final b = s.balanceWith(id);
    final (label, color) = _status(context, b.owesYou, b.youOwe);
    final history = s.historyWith(id);
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bg,
        title: Text(b.name, style: ts(17, 750, p.text)),
        actions: [
          IconButton(
            tooltip: 'Rename',
            icon: Icon(Icons.edit_rounded, color: p.textDim),
            onPressed: () => _rename(context, s, b),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          Center(child: Avatar(id: id, name: b.name, size: 64)),
          const SizedBox(height: 10),
          Center(child: Text(label == 'settled' ? 'All settled' : '${b.name.split(' ').first} $label', style: ts(18, 800, color))),
          if (b.kept > 0 || b.borrowed > 0 || (b.counted > 0 && b.counted < b.owesYou))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                [
                  if (b.forBills > 0) 'bills ${rupees(b.forBills)}',
                  if (b.kept > 0) 'their money with you ${rupees(b.kept)}',
                  if (b.borrowed > 0) 'borrowed ${rupees(b.borrowed)}',
                  if (b.counted > 0 && b.counted < b.owesYou) '${rupees(b.counted)} of it came from your month',
                ].join(' · '),
                textAlign: TextAlign.center,
                style: ts(12.5, 600, p.textDim),
              ),
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: PrimaryButton(
                  icon: Icons.call_split_rounded,
                  label: 'Split',
                  onTap: () => openSplit(context, pick: [id]),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PrimaryButton(
                  icon: Icons.handshake_rounded,
                  label: 'Settle up',
                  color: p.mint,
                  onTap: () => showSettleUp(
                    context,
                    from: b.youOwe > 0 ? me : id,
                    to: b.youOwe > 0 ? id : me,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const SectionTitle('History'),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: history.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text('Nothing yet', style: ts(13.5, 550, p.textDim)),
                  )
                : Column(children: [for (final x in history) HistoryTile(item: x)]),
          ),
        ],
      ),
    );
  }

  Future<void> _rename(BuildContext context, AppState s, PersonBalance b) async {
    final c = TextEditingController(text: b.name);
    final name = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Name'),
        content: TextField(controller: c, autofocus: true, textCapitalization: TextCapitalization.words),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Save')),
        ],
      ),
    );
    c.dispose();
    if (name != null && name.trim().isNotEmpty) await s.renamePerson(b.id, name);
  }
}

// ---------------------------------------------------------------- one group

/// A group: who pays whom (one line per pair, like PhonePe with "simplify" off), then every bill
/// and payment in it.
class GroupPage extends StatelessWidget {
  const GroupPage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final g = s.groupById(id);
    if (g == null) return const Scaffold();
    final bal = s.balances(group: id);
    final pairs = bal.pairs;
    final history = s.historyOf(id);
    final spent = s.book.liveBills.where((b) => b.group == id).fold(0, (a, b) => a + b.paise);
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bg,
        title: Text(g.name, style: ts(17, 750, p.text)),
        actions: [
          IconButton(
            tooltip: 'Edit group',
            icon: Icon(Icons.edit_rounded, color: p.textDim),
            onPressed: () => editGroup(context, group: g),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          Text(
            '${g.members.map(s.nameOf).join(', ')} · ${rupees(spent)} spent together',
            style: ts(13, 550, p.textDim),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: PrimaryButton(
                  icon: Icons.call_split_rounded,
                  label: 'Split',
                  onTap: () => openSplit(context, group: id),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PrimaryButton(
                  icon: Icons.handshake_rounded,
                  label: 'Settle up',
                  color: p.mint,
                  onTap: () => showSettleUp(context, group: id),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const SectionTitle('Who pays whom'),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: pairs.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text('Everyone is settled', style: ts(13.5, 600, p.mint)),
                  )
                : Column(
                    children: [
                      for (final t in pairs)
                        Pressable(
                          scale: .98,
                          onTap: () => showSettleUp(context, from: t.from, to: t.to, group: id),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              children: [
                                Avatar(id: t.from, name: s.nameOf(t.from), size: 32),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text.rich(
                                    TextSpan(
                                      children: [
                                        TextSpan(text: s.nameOf(t.from), style: ts(14, 700, p.text)),
                                        TextSpan(text: t.from == me ? ' pay ' : ' pays ', style: ts(14, 550, p.textDim)),
                                        TextSpan(text: s.nameOf(t.to), style: ts(14, 700, p.text)),
                                      ],
                                    ),
                                    maxLines: 2,
                                  ),
                                ),
                                Text(
                                  rupees(t.paise),
                                  style: ts(14.5, 800, t.to == me ? p.mint : (t.from == me ? p.amber : p.text), tabular: true),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 20),
          const SectionTitle('History'),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: history.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text('No bills yet', style: ts(13.5, 550, p.textDim)),
                  )
                : Column(children: [for (final x in history) HistoryTile(item: x)]),
          ),
        ],
      ),
    );
  }
}
