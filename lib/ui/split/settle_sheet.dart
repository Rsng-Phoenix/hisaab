// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../../data/money.dart';
import '../../data/split.dart';
import '../../data/store.dart';
import '../../state/app_state.dart';
import '../../state/splits.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/effects.dart';
import '../widgets/fields.dart';
import 'avatar.dart';

/// Settle up: who paid whom, how much, and how (UPI / cash). Replaces PhonePe's "balancing" bills.
/// [entry]: money you sent from your bank (paid by you, that amount). [pay]: edit a payment.
Future<Pay?> showSettleUp(
  BuildContext context, {
  String? from,
  String? to,
  String? group,
  Entry? entry,
  Pay? pay,
}) => showAppSheet<Pay>(context, _SettleSheet(from: from, to: to, group: group, entry: entry, pay: pay));

class _SettleSheet extends StatefulWidget {
  const _SettleSheet({this.from, this.to, this.group, this.entry, this.pay});
  final String? from, to, group;
  final Entry? entry;
  final Pay? pay;

  @override
  State<_SettleSheet> createState() => _SettleSheetState();
}

class _SettleSheetState extends State<_SettleSheet> {
  late String? _from = widget.pay?.from ?? (widget.entry != null ? me : widget.from);
  late String? _to = widget.pay?.to ?? widget.to;
  late String? _group = widget.pay?.group ?? widget.group;
  late PayVia _via = widget.pay?.via ?? (widget.entry != null ? PayVia.upi : PayVia.cash);
  late PayKind _kind = widget.pay?.kind ?? PayKind.settle;
  late final _amount = TextEditingController(
    text: widget.pay != null
        ? paiseToTyped(widget.pay!.paise)
        : widget.entry != null
        ? paiseToTyped(widget.entry!.paise)
        : '',
  );
  late final _note = TextEditingController(text: widget.pay?.note ?? '');
  bool _typed = false;

  Entry? get _entry => widget.entry ?? (widget.pay?.entry == null ? null : AppScope.read(context).byGid(widget.pay!.entry!));
  bool get _locked => _entry != null;

  @override
  void initState() {
    super.initState();
    if (widget.pay == null) _suggest();
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  /// What [_from] owes [_to] (in the group when one is picked, else overall).
  int _owed(AppState s) {
    final a = _from, b = _to;
    if (a == null || b == null || a == b) return 0;
    return math.max(0, s.balances(group: _group).of(a, b));
  }

  /// Fills the amount with what is owed, and picks the group where it is owed, until you type.
  void _suggest() {
    final s = AppScope.read(context);
    final a = _from, b = _to;
    if (a == null || b == null) return;
    if (widget.group == null && widget.pay == null) {
      String? best;
      var most = 0;
      for (final g in s.groups.where((g) => g.members.contains(a) && g.members.contains(b))) {
        final v = s.balances(group: g.id).of(a, b);
        if (v > most) {
          most = v;
          best = g.id;
        }
      }
      _group = best;
    }
    if (!_locked && !_typed) {
      final owed = _owed(s);
      _amount.text = owed > 0 ? paiseToTyped(owed) : '';
    }
  }

  Future<void> _pick(bool fromSide) async {
    final s = AppScope.read(context);
    if (_locked && fromSide) return;
    final g = s.groupById(_group);
    final ids = <String>{me, ...?g?.members, for (final x in s.people) x.id}.toList();
    final picked = await showAppSheet<String>(
      context,
      SheetScaffold(
        title: fromSide ? 'Who paid?' : 'Paid to',
        children: [
          for (final id in ids)
            if (id != (fromSide ? _to : _from))
              Pressable(
                onTap: () => Navigator.pop(context, id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Avatar(id: id, name: s.nameOf(id), size: 36),
                      const SizedBox(width: 12),
                      Expanded(child: Text(s.nameOf(id), style: ts(15, 650, context.pal.text))),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      fromSide ? _from = picked : _to = picked;
      if (_from != me && _to != me) _kind = PayKind.settle;
      _suggest();
    });
  }

  Future<void> _save() async {
    final s = AppScope.read(context);
    final paise = parsePaise(_amount.text);
    final pay = Pay(
      id: widget.pay?.id ?? newGid(),
      group: _group,
      at: widget.pay?.at ?? _entry?.at ?? s.now(),
      from: _from!,
      to: _to!,
      paise: paise,
      kind: _kind,
      via: _via,
      entry: _entry?.gid,
      note: _note.text.trim(),
    );
    final saved = await s.savePay(pay);
    if (!mounted) return;
    Haptics.mediumImpact();
    Navigator.pop(context, saved);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final paise = parsePaise(_amount.text);
    final owed = _owed(s);
    final ready = _from != null && _to != null && _from != _to && paise > 0;
    final withMe = _from == me || _to == me;
    final kinds = _from == me
        ? const [(PayKind.settle, 'Settling up'), (PayKind.giveBack, 'Their money back'), (PayKind.loan, 'Lending')]
        : const [(PayKind.settle, 'Paying back'), (PayKind.keep, 'Their money'), (PayKind.loan, 'Borrowed')];
    final g = s.groupById(_group);
    return SheetScaffold(
      title: widget.pay == null ? 'Settle up' : 'Edit payment',
      action: PrimaryButton(label: 'Save payment', onTap: ready ? _save : null),
      children: [
        // ---- who → whom
        Row(
          children: [
            Expanded(child: _Who(id: _from, label: 'Who paid', onTap: () => _pick(true))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Icon(Icons.arrow_forward_rounded, color: p.textDim),
            ),
            Expanded(child: _Who(id: _to, label: 'Paid to', onTap: () => _pick(false))),
          ],
        ),
        const FieldLabel('How much'),
        IgnorePointer(
          ignoring: _locked,
          child: MoneyField(
            controller: _amount,
            big: true,
            onChanged: (_) => setState(() => _typed = true),
          ),
        ),
        if (_from != null && _to != null && _from != _to)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '${s.nameOf(_from!)} ${_from == me ? 'owe' : 'owes'} ${_to == me ? 'you' : s.nameOf(_to!)} '
              '${owed > 0 ? rupees(owed) : 'nothing'}${g == null ? '' : ' in ${g.name}'}',
              style: ts(12.5, 600, p.textDim),
            ),
          ),
        const FieldLabel('Paid by'),
        Wrap(
          spacing: 8,
          children: [
            for (final v in [PayVia.upi, PayVia.cash])
              PillChip(
                label: v == PayVia.upi ? 'UPI / bank' : 'Cash',
                icon: v == PayVia.upi ? Icons.account_balance_rounded : Icons.payments_rounded,
                selected: _via == v,
                onTap: _locked ? null : () => setState(() => _via = v),
              ),
          ],
        ),
        if (withMe) ...[
          const FieldLabel('What is it'),
          SegmentSwitch(
            labels: [for (final k in kinds) k.$2],
            index: math.max(0, kinds.indexWhere((k) => k.$1 == _kind)),
            onChanged: (i) => setState(() => _kind = kinds[i].$1),
          ),
        ],
        const FieldLabel('Group'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            PillChip(dense: true, label: 'No group', selected: _group == null, onTap: () => setState(() => _group = null)),
            for (final x in s.groups.where((x) => (_from == null || x.members.contains(_from)) && (_to == null || x.members.contains(_to))))
              PillChip(
                dense: true,
                label: x.name,
                selected: _group == x.id,
                onTap: () => setState(() {
                  _group = x.id;
                  if (!_typed && !_locked) {
                    final o = _owed(s);
                    _amount.text = o > 0 ? paiseToTyped(o) : '';
                  }
                }),
              ),
          ],
        ),
        const FieldLabel('Note'),
        TextField(
          controller: _note,
          textCapitalization: TextCapitalization.sentences,
          style: ts(15, 600, p.text),
          decoration: const InputDecoration(hintText: 'Optional'),
        ),
        if (ready && paise > owed && owed > 0 && _kind == PayKind.settle)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              '${rupees(paise - owed)} more than owed: the other side will owe it back',
              style: ts(12.5, 650, p.amber),
            ),
          ),
      ],
    );
  }
}

class _Who extends StatelessWidget {
  const _Who({required this.id, required this.label, required this.onTap});
  final String? id;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(18)),
        child: Column(
          children: [
            id == null
                ? Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.line, width: 1.4)),
                    child: Icon(Icons.person_add_alt_1_rounded, color: p.textDim, size: 20),
                  )
                : Avatar(id: id!, name: s.nameOf(id!), size: 44),
            const SizedBox(height: 6),
            Text(
              id == null ? label : s.nameOf(id!),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ts(13.5, 700, id == null ? p.textDim : p.text),
            ),
          ],
        ),
      ),
    );
  }
}
