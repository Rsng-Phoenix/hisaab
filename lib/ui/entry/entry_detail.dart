// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/categories.dart';
import '../../data/models.dart';
import '../../data/money.dart';
import '../../data/people_models.dart';
import '../../data/plan_models.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/entry_tile.dart';
import '../people/deal_detail.dart';
import '../people/split_editor.dart';
import 'entry_sheet.dart';

Future<void> showEntryDetail(BuildContext context, Entry entry) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.pal.surface,
    builder: (_) => EntryDetail(gid: entry.gid),
  );
}

/// Read view of one entry: amount, facts, actions and the full edit history.
class EntryDetail extends StatelessWidget {
  const EntryDetail({super.key, required this.gid});
  final String gid;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final e = state.byGid(gid);
    if (e == null) return const SizedBox(height: 200);
    final p = context.pal;
    final cat = categoryNamed(e.category);
    final color = e.voided ? p.textFaint : kindColor(context, e.kind);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .72,
      minChildSize: .4,
      maxChildSize: .95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(4)),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              IconBubble(icon: cat.icon, color: cat.color, size: 52),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(19, 750, p.text)),
                    const SizedBox(height: 3),
                    Text('${e.kind.label} · ${e.category}${e.voided ? ' · void' : ''}', style: ts(13, 600, p.textDim)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '${kindSign(e.kind)}${rupees(e.paise)}',
              style: ts(
                40,
                800,
                color,
                tabular: true,
                spacing: -1,
              ).copyWith(decoration: e.voided ? TextDecoration.lineThrough : null),
            ),
          ),
          if (_dealOf(state, e) != null) ...[
            const SizedBox(height: 16),
            Pressable(
              onTap: () => showDealDetail(context, _dealOf(state, e)!),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: p.sky.withValues(alpha: .10), borderRadius: BorderRadius.circular(16)),
                child: Row(
                  children: [
                    Icon(Icons.call_split_rounded, color: p.sky),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Your share of a ${rupees(_dealOf(state, e)!.total)} split · edit or void it there',
                        style: ts(13, 650, p.text),
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: p.textDim),
                  ],
                ),
              ),
            ),
          ] else ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _Action(
                    icon: Icons.edit_rounded,
                    label: 'Edit',
                    onTap: e.voided
                        ? null
                        : () async {
                            final before = e;
                            final saved = await showEntrySheet(context, editing: e);
                            if (saved != null && context.mounted) {
                              toast(
                                context,
                                'Changes saved · old version kept in history',
                                action: 'Undo',
                                onAction: () {
                                  state.revise(before.copyWith());
                                },
                              );
                            }
                          },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _Action(
                    icon: e.important ? Icons.star_rounded : Icons.star_outline_rounded,
                    label: e.important ? 'Starred' : 'Star',
                    color: p.amber,
                    active: e.important,
                    onTap: e.voided ? null : () => state.revise(e.copyWith(important: !e.important)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _Action(
                    icon: e.voided ? Icons.restore_rounded : Icons.block_rounded,
                    label: e.voided ? 'Restore' : 'Void',
                    color: e.voided ? p.mint : p.coral,
                    onTap: () async {
                      if (!e.voided) {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (c) => AlertDialog(
                            title: const Text('Void this entry?'),
                            content: const Text(
                              'It stops counting in your totals but stays in the ledger, crossed out. You can restore it any time.',
                            ),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
                              TextButton(
                                onPressed: () => Navigator.pop(c, true),
                                child: Text('Void', style: TextStyle(color: p.coral)),
                              ),
                            ],
                          ),
                        );
                        if (ok != true) return;
                      }
                      await state.setVoid(e, !e.voided);
                    },
                  ),
                ),
              ],
            ),
          ],
          if (e.kind == EntryKind.spent && !e.voided && e.link == null && e.dealId == null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Pressable(
                onTap: () async {
                  final c = await showSplitSheet(context, total: e.paise);
                  if (c == null || c.people.isEmpty || !context.mounted) return;
                  final d = await state.splitExisting(e, c);
                  if (d == null || !context.mounted) return;
                  final others = d.total - d.shareOf(me);
                  Navigator.pop(context);
                  toast(context, others > 0 ? 'Split · others owe you ${rupees(others)}' : 'Split saved');
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: p.sky.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: p.sky.withValues(alpha: .35)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.call_split_rounded, size: 18, color: p.sky),
                      const SizedBox(width: 6),
                      Text('Split this with people or a group', style: ts(13.5, 700, p.text)),
                    ],
                  ),
                ),
              ),
            ),
          if (e.kind == EntryKind.spent && !e.voided && e.link == null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Pressable(
                onTap: () async {
                  await state.addShortcut(
                    Shortcut(title: e.title, paise: e.paise, category: e.category, method: e.method),
                  );
                  if (context.mounted) toast(context, '"${e.title}" added to Home as a one-tap shortcut');
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: p.line),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.bolt_rounded, size: 18, color: p.amber),
                      const SizedBox(width: 6),
                      Text('Make it a one-tap shortcut', style: ts(13.5, 700, p.text)),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 18),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: [
                _Fact(Icons.event_rounded, 'When', DateFormat('EEE, d MMM y · h:mm a').format(e.at)),
                _Fact(methodNamed(e.method).icon, 'Paid via', e.method, last: e.remindAt == null && e.note.isEmpty),
                if (e.remindAt != null)
                  _Fact(
                    Icons.notifications_active_rounded,
                    'Reminder',
                    DateFormat('EEE, d MMM · h:mm a').format(e.remindAt!),
                    last: e.note.isEmpty,
                  ),
                if (e.note.isNotEmpty) _Fact(Icons.sticky_note_2_outlined, 'Note', e.note, last: true),
              ],
            ),
          ),
          const SizedBox(height: 22),
          _History(gid: e.gid, tick: state.lastSavedTick),
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, this.onTap, this.color, this.active = false});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = color ?? p.text;
    final enabled = onTap != null;
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: context.motion(220),
        height: 64,
        decoration: BoxDecoration(
          color: active ? c.withValues(alpha: .14) : p.surface2,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Opacity(
          opacity: enabled ? 1 : .4,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: c, size: 21),
              const SizedBox(height: 4),
              Text(label, style: ts(12.5, 700, p.text)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.icon, this.label, this.value, {this.last = false});
  final IconData icon;
  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: p.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: p.textDim),
          const SizedBox(width: 12),
          SizedBox(width: 80, child: Text(label, style: ts(13.5, 600, p.textDim))),
          Expanded(
            child: Text(value, textAlign: TextAlign.right, style: ts(13.5, 650, p.text)),
          ),
        ],
      ),
    );
  }
}

/// Every revision of the entry, newest first, with what changed.
class _History extends StatelessWidget {
  const _History({required this.gid, required this.tick});
  final String gid;
  final int tick;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final state = AppScope.read(context);
    return FutureBuilder<List<Entry>>(
      key: ValueKey(tick),
      future: state.history(gid),
      builder: (context, snap) {
        final h = snap.data;
        if (h == null) return const SizedBox(height: 60);
        final items = <Widget>[];
        for (var i = h.length - 1; i >= 0; i--) {
          final changes = i == 0 ? ['Created'] : Entry.diff(h[i - 1], h[i], rupees);
          items.add(
            FadeSlideIn(
              index: h.length - 1 - i,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        margin: const EdgeInsets.only(top: 4),
                        decoration: BoxDecoration(color: i == h.length - 1 ? p.accent : p.line, shape: BoxShape.circle),
                      ),
                      if (i > 0) Container(width: 2, height: 34.0 + 16 * (changes.length - 1), color: p.line),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Rev ${h[i].rev} · ${DateFormat('d MMM y, h:mm a').format(h[i].createdAt)}',
                            style: ts(12.5, 700, p.textDim),
                          ),
                          const SizedBox(height: 2),
                          for (final c in changes) Text(c, style: ts(13.5, 600, p.text)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [SectionTitle('History · ${h.length} ${h.length == 1 ? 'version' : 'versions'}'), ...items],
        );
      },
    );
  }
}

/// The split this entry is your share of (new entries carry dealId; older ones a 'd:' link).
Deal? _dealOf(AppState s, Entry e) {
  final gid = e.dealId ?? (e.link != null && e.link!.startsWith('d:') ? e.link!.substring(2) : null);
  return gid == null ? null : s.dealByGid(gid);
}
