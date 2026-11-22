// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../data/categories.dart';
import '../../data/models.dart';
import '../../data/money.dart';
import '../../data/people_models.dart';
import '../../data/store.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'avatar.dart';
import 'people_editors.dart';
import 'split_editor.dart';

enum DealMode { expense, lend, borrow, settle }

/// One sheet for every kind of money between people.
/// * expense: a shared bill (title, amount, who paid, how it's split) - optionally in a group
/// * lend / borrow: money given to / taken from one person
/// * settle: someone paying someone back (partial is fine)
Future<Deal?> showDealSheet(
  BuildContext context, {
  required DealMode mode,
  String? personId,
  String? groupId,
  Deal? editing,
  String? from,
  String? to,
  int? amount,
}) => showAppSheet<Deal>(
  context,
  _DealSheet(mode: mode, personId: personId, groupId: groupId, editing: editing, from: from, to: to, amount: amount),
);

class _DealSheet extends StatefulWidget {
  const _DealSheet({required this.mode, this.personId, this.groupId, this.editing, this.from, this.to, this.amount});
  final DealMode mode;
  final String? personId;
  final String? groupId;
  final Deal? editing;
  final String? from;
  final String? to;
  final int? amount;

  @override
  State<_DealSheet> createState() => _DealSheetState();
}

class _DealSheetState extends State<_DealSheet> {
  late DealMode _mode = widget.mode;
  late final TextEditingController _title = TextEditingController(text: widget.editing?.title ?? '');
  late final TextEditingController _amount = TextEditingController(
    text: widget.editing != null
        ? paiseToTyped(widget.editing!.total)
        : (widget.amount == null || widget.amount == 0 ? '' : paiseToTyped(widget.amount!)),
  );
  late DateTime _at = widget.editing?.at ?? DateTime.now();
  late String _category = widget.editing?.category ?? 'Food';
  late SplitConfig _split;
  late String? _person = widget.personId;
  // settle: who pays whom
  late String _from;
  late String _to;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    final s = AppScope.read(context);
    if (e != null) {
      _split = SplitConfig(
        payer: e.payer,
        people: e.shares.keys.toList(),
        // Percent / share splits come back as exact amounts so editing never loses the original split.
        mode: e.mode == SplitMode.equal ? SplitMode.equal : SplitMode.exact,
        values: e.mode == SplitMode.equal ? const {} : e.shares,
        groupId: e.groupId,
      );
    } else if (widget.groupId != null) {
      final g = s.groupById(widget.groupId!);
      _split = SplitConfig(payer: me, people: g?.everyone ?? [me], groupId: widget.groupId);
    } else {
      _split = SplitConfig(payer: me, people: [me, ?widget.personId]);
    }
    if (e != null && e.kind == DealKind.settle) {
      _from = e.payer;
      _to = e.shares.keys.first;
    } else {
      final pid = widget.personId;
      final bal = pid == null ? 0 : s.balanceOf(pid);
      _from = widget.from ?? (bal > 0 ? pid! : me);
      _to = widget.to ?? (bal > 0 ? me : (pid ?? me));
    }
    if (e != null && e.kind == DealKind.split && e.shares.length == 1 && !e.shares.containsKey(e.payer)) {
      // A loan: one person owes the payer the full amount.
      _mode = e.payer == me ? DealMode.lend : DealMode.borrow;
      _person = e.payer == me ? e.shares.keys.first : e.payer;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    super.dispose();
  }

  int get _paise => parsePaise(_amount.text);

  Deal? _build(AppState s) {
    final total = _paise;
    if (total <= 0) return null;
    final gid = widget.editing?.gid ?? newGid();
    final base = widget.editing;
    final note = base?.note ?? '';
    switch (_mode) {
      case DealMode.expense:
        if (_title.text.trim().isEmpty) return null;
        if (!_split.people.any((x) => x != me || _split.payer != me)) return null;
        return s.buildSplit(
          gid: gid,
          title: _title.text.trim(),
          total: total,
          config: _split,
          at: _at,
          category: _category,
          note: note,
        );
      case DealMode.lend:
      case DealMode.borrow:
        final pid = _person;
        if (pid == null) return null;
        final lend = _mode == DealMode.lend;
        final title = _title.text.trim().isEmpty
            ? (lend ? 'Lent to ${s.nameOf(pid)}' : 'Borrowed from ${s.nameOf(pid)}')
            : _title.text.trim();
        return Deal(
          gid: gid,
          title: title,
          total: total,
          payer: lend ? me : pid,
          shares: {lend ? pid : me: total},
          mode: SplitMode.exact,
          groupId: widget.groupId,
          at: _at,
          note: note,
          category: 'Other',
          createdAt: s.now(),
        );
      case DealMode.settle:
        if (_from == _to) return null;
        return Deal(
          gid: gid,
          kind: DealKind.settle,
          title: _title.text.trim().isEmpty ? '${s.nameOf(_from)} paid ${s.nameOf(_to)}' : _title.text.trim(),
          total: total,
          payer: _from,
          shares: {_to: total},
          mode: SplitMode.exact,
          groupId: widget.groupId ?? base?.groupId,
          at: _at,
          note: note,
          category: 'Other',
          createdAt: s.now(),
        );
    }
  }

  Future<void> _save() async {
    final s = AppScope.read(context);
    final d = _build(s);
    if (d == null) {
      HapticFeedback.heavyImpact();
      return;
    }
    HapticFeedback.mediumImpact();
    final saved = widget.editing == null ? await s.addDeal(d) : await s.reviseDeal(d);
    if (mounted) Navigator.pop(context, saved);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final valid = _build(s) != null;
    final title = switch (_mode) {
      DealMode.expense => widget.editing == null ? 'Shared expense' : 'Edit shared expense',
      DealMode.lend => 'You lent money',
      DealMode.borrow => 'You borrowed money',
      DealMode.settle => 'Settle up',
    };

    return SheetScaffold(
      title: title,
      action: PrimaryButton(
        label: widget.editing == null ? 'Save' : 'Save changes',
        icon: Icons.check_rounded,
        onTap: valid ? _save : null,
      ),
      children: [
        if (widget.editing == null && _mode != DealMode.settle) ...[
          Row(
            children: [
              for (final m in [DealMode.expense, DealMode.lend, DealMode.borrow]) ...[
                Expanded(
                  child: PillChip(
                    dense: true,
                    label: switch (m) {
                      DealMode.expense => 'Split bill',
                      DealMode.lend => 'I lent',
                      DealMode.borrow => 'I borrowed',
                      DealMode.settle => '',
                    },
                    selected: _mode == m,
                    onTap: () => setState(() => _mode = m),
                  ),
                ),
                if (m != DealMode.borrow) const SizedBox(width: 6),
              ],
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (_mode == DealMode.settle) _settleHeader(s, p),
        MoneyField(controller: _amount, onChanged: (_) => setState(() {}), big: true),
        const SizedBox(height: 10),
        TextField(
          controller: _title,
          onChanged: (_) => setState(() {}),
          textCapitalization: TextCapitalization.sentences,
          style: ts(15.5, 650, p.text),
          decoration: InputDecoration(
            hintText: switch (_mode) {
              DealMode.expense => 'What was it? (Dinner, groceries…)',
              DealMode.settle => 'Note (optional)',
              _ => 'What for? (optional)',
            },
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            PillChip(
              label: DateFormat('d MMM y').format(_at),
              icon: Icons.event_rounded,
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _at,
                  firstDate: DateTime(2000),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (d != null) setState(() => _at = DateTime(d.year, d.month, d.day, _at.hour, _at.minute));
              },
            ),
            if (_mode == DealMode.expense)
              PillChip(
                label: _category,
                icon: categoryNamed(_category).icon,
                color: categoryNamed(_category).color,
                selected: true,
                onTap: () async {
                  final c = await showAppSheet<String>(
                    context,
                    SheetScaffold(
                      title: 'Category',
                      children: [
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
                                selected: c.name == _category,
                                onTap: () => Navigator.pop(context, c.name),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                      ],
                    ),
                  );
                  if (c != null) setState(() => _category = c);
                },
              ),
          ],
        ),
        if (_mode == DealMode.expense) ...[
          const SizedBox(height: 4),
          SplitEditor(total: _paise <= 0 ? 100 : _paise, config: _split, onChanged: (c) => setState(() => _split = c)),
        ],
        if (_mode == DealMode.lend || _mode == DealMode.borrow) ...[
          FieldLabel(_mode == DealMode.lend ? 'Lent to' : 'Borrowed from'),
          PeoplePicker(selected: {?_person}, onToggle: (id) => setState(() => _person = _person == id ? null : id)),
          if (_person != null && _paise > 0) ...[
            const SizedBox(height: 12),
            Text(
              _mode == DealMode.lend
                  ? '${s.nameOf(_person!)} will owe you ${rupees(_paise)} more.'
                  : 'You will owe ${s.nameOf(_person!)} ${rupees(_paise)} more.',
              style: ts(13, 650, p.mint),
            ),
          ],
        ],
        const SizedBox(height: 10),
      ],
    );
  }

  Widget _settleHeader(AppState s, Palette p) {
    // Who pays whom: tap the arrow to flip.
    Widget side(String id) => Column(
      children: [
        PersonAvatar(id: id, size: 52),
        const SizedBox(height: 6),
        Text(s.nameOf(id), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13.5, 700, p.text)),
      ],
    );
    final other = _from == me ? _to : _from;
    final bal = other == me ? 0 : s.balanceOf(other);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: side(_from)),
              Pressable(
                onTap: () => setState(() {
                  final t = _from;
                  _from = _to;
                  _to = t;
                }),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: p.surface2, shape: BoxShape.circle),
                  child: Icon(Icons.arrow_forward_rounded, color: p.mint),
                ),
              ),
              Expanded(child: side(_to)),
            ],
          ),
          const SizedBox(height: 10),
          if (other != me && bal != 0)
            Pressable(
              onTap: () => setState(() => _amount.text = paiseToTyped(bal.abs())),
              child: Text(
                bal > 0
                    ? '${s.nameOf(other)} owes you ${rupees(bal)} · tap to fill'
                    : 'You owe ${s.nameOf(other)} ${rupees(-bal)} · tap to fill',
                style: ts(12.5, 650, p.textDim),
              ),
            ),
        ],
      ),
    );
  }
}
