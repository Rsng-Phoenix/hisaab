// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../../data/money.dart';
import '../../data/owe.dart';
import '../../data/split.dart';
import '../../data/plan_icons.dart';
import '../../data/plan_models.dart';
import '../../state/app_state.dart';
import '../../state/banks.dart';
import '../../state/splits.dart';
import '../split/split_screen.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// Opens the right screen for a popup / entry button: "split" (also "others" from older popups),
/// "aside" or "from".
Future<void> showNotMineSheet(BuildContext context, String what, Entry e) => switch (what) {
  'split' || 'others' => openSplit(context, entry: e, pick: _paidBefore(context, e)),
  'aside' => showAppSheet<void>(context, SetAsideSheet(entry: e)),
  _ => showAppSheet<void>(context, FromSomeoneSheet(entry: e)),
};

/// The person this payee turned out to be last time (so the split starts with them ticked).
List<String> _paidBefore(BuildContext context, Entry e) {
  final who = AppScope.read(context).personForPayee(payeeOf(e));
  return who == null ? const [] : [who.id];
}

/// Name chips (people you split with) plus a field for a new name. One pick.
class _OnePerson extends StatelessWidget {
  const _OnePerson({required this.names, required this.picked, required this.onPick, required this.input});
  final List<String> names;
  final String? picked;
  final ValueChanged<String> onPick;
  final TextEditingController input;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    void addTyped() {
      final n = input.text.trim();
      if (n.isEmpty) return;
      input.clear();
      onPick(n);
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
                for (final n in names) PillChip(dense: true, label: n, selected: picked == n, onTap: () => onPick(n)),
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
            suffixIcon: IconButton(
              icon: Icon(Icons.add_rounded, color: p.accent),
              onPressed: addTyped,
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- from a friend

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
    _who = s.paybackMatch(widget.entry.paise, payee: payeeOf(widget.entry))?.name;
    final before = s.book.livePays.where((x) => x.entry == widget.entry.gid && x.to == me).firstOrNull;
    if (before != null) {
      _who = s.nameOf(before.from);
      _how = switch (before.kind) {
        PayKind.loan => OweIn.borrow,
        PayKind.keep => OweIn.keep,
        _ => OweIn.back,
      };
      _amount.text = paiseToTyped(before.paise);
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
    final known = who == null ? null : s.personNamed(who);
    final o = known == null ? null : s.balanceWith(known.id);
    final ok = who != null && paise > 0 && paise <= e.paise;
    final refund = who != null && _how == OweIn.back ? s.paybackRefund(who, paise) : 0;
    final names = {for (final x in s.personBalances) x.name, ?who}.toList();
    return SheetScaffold(
      title: 'From a friend · ${rupees(e.paise)}',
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
                  toast(
                    context,
                    '${_how.label} · $who · ${refund > 0 ? '${rupees(refund)} back to you' : 'not income'}',
                  );
                }
              },
      ),
      children: [
        Text(e.title, style: ts(13.5, 600, p.textDim)),
        const FieldLabel('Who sent it'),
        _OnePerson(
          names: names,
          picked: who,
          onPick: (n) => setState(() => _who = _who == n ? null : n),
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
              if (refund > 0) '${rupees(refund)} back into your month: you had paid it from your own money',
              if (paise > refund) '${refund > 0 ? 'Rest' : 'It'} is not counted as income',
              ...switch (_how) {
                OweIn.back => [
                  if ((o?.owesYou ?? 0) > 0) '$who owed you ${rupees(o!.owesYou)}',
                  if (paise > (o?.owesYou ?? 0))
                    '${rupees(paise - (o?.owesYou ?? 0))} more than they owed: kept as their money',
                ],
                OweIn.keep => ['$who\'s money with you: ${rupees((o?.kept ?? 0) + paise)}'],
                OweIn.borrow => ['You will return ${rupees((o?.borrowed ?? 0) + paise)} to $who'],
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
          row(planIcon(i.icon), Color(i.color), i.name, 'Set aside done · ${slotSub(i)}', () async {
            await s.addAsideFromEntry(i, e);
            await _pick(
              s,
              (x) => x.copyWith(kind: EntryKind.spent, link: i.id, category: i.category),
              'Set aside for ${i.name} · done',
            );
          }),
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
