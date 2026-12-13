// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../../data/money.dart';
import '../../data/owe.dart';
import '../../data/plan_icons.dart';
import '../../data/plan_models.dart';
import '../../state/app_state.dart';
import '../../state/banks.dart';
import '../../state/owes.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// Opens the right sheet for a popup button: "others", "aside" or "from".
Future<void> showNotMineSheet(BuildContext context, String what, Entry e) => switch (what) {
  'others' => showAppSheet<void>(context, ForSomeoneSheet(entry: e)),
  'aside' => showAppSheet<void>(context, SetAsideSheet(entry: e)),
  _ => showAppSheet<void>(context, FromSomeoneSheet(entry: e)),
};

/// Name chips (recent first) plus a field for a new name.
class _PeoplePicker extends StatelessWidget {
  const _PeoplePicker({required this.names, required this.picked, required this.onToggle, required this.input});
  final List<String> names;
  final Set<String> picked;
  final ValueChanged<String> onToggle;
  final TextEditingController input;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    void addTyped() {
      final n = input.text.trim();
      if (n.isEmpty) return;
      input.clear();
      onToggle(n);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (names.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final n in names)
                  PillChip(dense: true, label: n, selected: picked.contains(n), onTap: () => onToggle(n)),
              ],
            ),
          ),
        TextField(
          controller: input,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => addTyped(),
          style: ts(15, 650, p.text),
          decoration: InputDecoration(
            hintText: names.isEmpty ? 'Name' : 'Someone new',
            suffixIcon: IconButton(icon: Icon(Icons.add_rounded, color: p.accent), onPressed: addTyped),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- for someone

/// Money out that was (partly) for other people. Their part leaves your spending and goes on the
/// Owes me tab; for someone whose money you keep, it comes out of their money instead.
class ForSomeoneSheet extends StatefulWidget {
  const ForSomeoneSheet({super.key, required this.entry});
  final Entry entry;

  @override
  State<ForSomeoneSheet> createState() => _ForSomeoneSheetState();
}

class _ForSomeoneSheetState extends State<ForSomeoneSheet> {
  final _input = TextEditingController();
  final _amounts = <String, TextEditingController>{};
  final _order = <String>[];
  late bool _meToo;
  var _typedByHand = false;

  @override
  void initState() {
    super.initState();
    final s = AppScope.read(context);
    final before = s.othersOf(widget.entry.gid);
    for (final b in before) {
      _order.add(b.name);
      _amounts[b.name] = TextEditingController(text: paiseToTyped(b.move.size));
    }
    _typedByHand = before.isNotEmpty;
    _meToo = before.isEmpty || widget.entry.mine > 0;
  }

  @override
  void dispose() {
    _input.dispose();
    for (final c in _amounts.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _toggle(String name) {
    setState(() {
      if (_order.contains(name)) {
        _order.remove(name);
        _amounts.remove(name)?.dispose();
      } else {
        _order.add(name);
        _amounts[name] = TextEditingController();
      }
      if (!_typedByHand) _share();
    });
  }

  /// Equal shares, rounded to the rupee; your share takes the rounding.
  void _share() {
    if (_order.isEmpty) return;
    final heads = _order.length + (_meToo ? 1 : 0);
    final each = (widget.entry.paise / heads / 100).round() * 100;
    for (var i = 0; i < _order.length; i++) {
      final last = !_meToo && i == _order.length - 1;
      final v = last ? widget.entry.paise - each * (_order.length - 1) : each;
      _amounts[_order[i]]!.text = paiseToTyped(v);
    }
  }

  Map<String, int> get _shares => {for (final n in _order) n: parsePaise(_amounts[n]!.text)};
  int get _theirs => _shares.values.fold(0, (a, v) => a + v);

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final p = context.pal;
    final e = widget.entry;
    final theirs = _theirs;
    final ok = _order.isNotEmpty && theirs > 0 && theirs <= e.paise && _shares.values.every((v) => v > 0);
    final names = {...s.oweNames, ..._order}.toList();
    return SheetScaffold(
      title: 'For someone · ${rupees(e.paise)}',
      trailing: e.others > 0
          ? TextButton(
              onPressed: () async {
                await s.clearOthers(e);
                if (context.mounted) {
                  Navigator.pop(context);
                  toast(context, 'All yours again · ${e.title}');
                }
              },
              child: Text('All mine', style: ts(13, 750, p.accent)),
            )
          : null,
      action: PrimaryButton(
        label: ok ? 'Save · theirs ${rupees(theirs)}' : 'Save',
        onTap: !ok
            ? null
            : () async {
                final shares = _shares;
                await s.payFor(e, shares);
                if (context.mounted) {
                  Navigator.pop(context);
                  toast(context, 'Not yours: ${rupees(theirs)} · on Owes me');
                }
              },
      ),
      children: [
        Text(e.title, style: ts(13.5, 600, p.textDim)),
        const FieldLabel('Who was it for'),
        _PeoplePicker(names: names, picked: _order.toSet(), onToggle: _toggle, input: _input),
        const SizedBox(height: 6),
        SwitchRow(
          title: 'I had a share too',
          sub: 'Off: the whole amount was theirs',
          value: _meToo,
          onChanged: (v) => setState(() {
            _meToo = v;
            _typedByHand = false;
            _share();
          }),
        ),
        if (_order.isNotEmpty) ...[
          const FieldLabel('Their part'),
          for (final n in _order)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(child: Text(n, style: ts(15, 700, p.text), overflow: TextOverflow.ellipsis)),
                  SizedBox(
                    width: 150,
                    child: MoneyField(
                      controller: _amounts[n]!,
                      onChanged: (_) => setState(() => _typedByHand = true),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          _Summary(
            lines: [
              'Yours ${rupees(e.paise - theirs < 0 ? 0 : e.paise - theirs)} stays in spending',
              for (final n in _order)
                if (parsePaise(_amounts[n]!.text) > 0) s.payForPreview(n, parsePaise(_amounts[n]!.text)),
              if (theirs > e.paise) 'Their part is more than the payment',
            ],
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------- from someone

/// Money in from a person: paying you back, their money to keep, or a loan. Not your income.
class FromSomeoneSheet extends StatefulWidget {
  const FromSomeoneSheet({super.key, required this.entry});
  final Entry entry;

  @override
  State<FromSomeoneSheet> createState() => _FromSomeoneSheetState();
}

class _FromSomeoneSheetState extends State<FromSomeoneSheet> {
  final _input = TextEditingController();
  late final _amount = TextEditingController(text: paiseToTyped(widget.entry.paise));
  String? _who;
  var _how = OweIn.back;

  @override
  void initState() {
    super.initState();
    final s = AppScope.read(context);
    _who = s.paybackMatch(widget.entry.paise)?.name;
    final before = s.othersOf(widget.entry.gid);
    if (before.isNotEmpty) {
      final m = before.first.move;
      _who = before.first.name;
      _how = m.back > 0 ? OweIn.borrow : (m.paise < 0 ? OweIn.back : OweIn.keep);
      _amount.text = paiseToTyped(widget.entry.others);
    }
  }

  @override
  void dispose() {
    _input.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final p = context.pal;
    final e = widget.entry;
    final paise = parsePaise(_amount.text);
    final who = _who;
    final o = who == null ? null : s.oweNamed(who);
    final ok = who != null && paise > 0 && paise <= e.paise;
    final names = {...s.oweNames, ?who}.toList();
    return SheetScaffold(
      title: 'From someone · ${rupees(e.paise)}',
      trailing: e.others > 0
          ? TextButton(
              onPressed: () async {
                await s.clearOthers(e);
                if (context.mounted) {
                  Navigator.pop(context);
                  toast(context, 'Counted as income again');
                }
              },
              child: Text("It's income", style: ts(13, 750, p.accent)),
            )
          : null,
      action: PrimaryButton(
        label: 'Save',
        onTap: !ok
            ? null
            : () async {
                await s.takeFrom(e, who, paise, _how);
                if (context.mounted) {
                  Navigator.pop(context);
                  toast(context, '${_how.label} · $who · not income');
                }
              },
      ),
      children: [
        Text(e.title, style: ts(13.5, 600, p.textDim)),
        const FieldLabel('Who sent it'),
        _PeoplePicker(
          names: names,
          picked: {?who},
          onToggle: (n) => setState(() => _who = _who == n ? null : n),
          input: _input,
        ),
        const FieldLabel('What is it'),
        SegmentSwitch(
          labels: const ['Paying back', 'Their money', 'Borrowed'],
          index: _how.index,
          onChanged: (i) => setState(() => _how = OweIn.values[i]),
        ),
        const FieldLabel('How much of it'),
        MoneyField(controller: _amount, onChanged: (_) => setState(() {})),
        const SizedBox(height: 12),
        if (who != null && paise > 0)
          _Summary(
            lines: [
              'Not counted as income',
              ...switch (_how) {
                OweIn.back => [
                  if ((o?.paise ?? 0) > 0) '$who owed you ${rupees(o!.paise)}',
                  if (paise > (o?.paise ?? 0))
                    '${rupees(paise - (o?.paise ?? 0))} more than they owed: kept as their money',
                ],
                OweIn.keep => ['$who\'s money with you: ${rupees((o?.held ?? 0) + paise)}'],
                OweIn.borrow => ['You will return ${rupees((o?.back ?? 0) + paise)} to $who'],
              },
              if (paise > e.paise) 'That is more than came in',
            ],
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- set aside

/// Money out that was not spending: a set-aside / bill, a goal, savings, or your own other account.
class SetAsideSheet extends StatefulWidget {
  const SetAsideSheet({super.key, required this.entry});
  final Entry entry;

  @override
  State<SetAsideSheet> createState() => _SetAsideSheetState();
}

class _SetAsideSheetState extends State<SetAsideSheet> {
  var _remember = false;

  /// The UPI ID the money went to, from the SMS note.
  String? get _upi => RegExp(r'[\w.\-]+@[\w.]+').firstMatch(widget.entry.note)?[0];

  Future<void> _pick(AppState s, Entry Function(Entry) change, String said) async {
    var e = widget.entry;
    if (e.others > 0) e = await s.clearOthers(e);
    final upi = _upi;
    if (_remember && upi != null) await s.setOwnUpi(upi, true);
    await s.revise(change(e));
    if (mounted) {
      Navigator.pop(context);
      toast(context, said);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final p = context.pal;
    final e = widget.entry;
    final upi = _upi;
    Widget row(IconData icon, Color color, String title, String sub, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Pressable(
        scale: .98,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(18)),
          child: Row(
            children: [
              IconBubble(icon: icon, color: color, size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, 700, p.text)),
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12.5, 550, p.textDim)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    String slotSub(PlanItem i) => '${rupees(i.paise)} · ${i.category}';
    return SheetScaffold(
      title: 'Set aside · ${rupees(e.paise)}',
      children: [
        Text('${e.title} · not spending. Pick where it went.', style: ts(13.5, 600, p.textDim)),
        const SizedBox(height: 14),
        if (upi != null) ...[
          SwitchRow(
            title: 'Always my account',
            sub: '$upi: money sent there is never spending',
            value: _remember,
            onChanged: (v) => setState(() => _remember = v),
          ),
          const SizedBox(height: 8),
        ],
        row(
          Icons.account_balance_rounded,
          p.sky,
          'My other account',
          'Just moved, not spent',
          () => _pick(s, (x) => x.copyWith(voided: true), 'Moved to your account · not counted'),
        ),
        for (final i in s.activePayments)
          row(
            planIcon(i.icon),
            Color(i.color),
            i.name,
            'Set aside done · ${slotSub(i)}',
            () => _pick(
              s,
              (x) => x.copyWith(kind: EntryKind.spent, link: i.id, category: i.category),
              'Set aside for ${i.name} · done',
            ),
          ),
        for (final i in s.activeGoals)
          row(
            planIcon(i.icon),
            Color(i.color),
            i.name,
            'Goal · ${rupees(i.paise)}',
            () => _pick(
              s,
              (x) => x.copyWith(kind: EntryKind.moved, link: i.id, category: 'Goal'),
              'Saved towards ${i.name}',
            ),
          ),
        row(
          Icons.savings_rounded,
          p.mint,
          'Savings',
          'Counted as saved this month',
          () => _pick(
            s,
            (x) => x.copyWith(kind: EntryKind.moved, category: 'Savings', clearLink: true),
            'Counted as savings',
          ),
        ),
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.lines});
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final shown = lines.where((l) => l.isNotEmpty).toList();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < shown.length; i++)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
              child: Text(shown[i], style: ts(i == 0 ? 13.5 : 13, i == 0 ? 750 : 600, p.text)),
            ),
        ],
      ),
    );
  }
}
