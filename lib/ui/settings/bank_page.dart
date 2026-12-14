// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/money.dart';
import '../../data/sms_senders.dart';
import '../../state/app_state.dart';
import '../../state/banks.dart';
import '../../state/splits.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../plan/upcoming_tab.dart' show AddButton;
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// Bank balance: the real money in each account, beside the budget (never mixed into it).
class BankPage extends StatelessWidget {
  const BankPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final list = s.banks;
    final when = DateFormat('d MMM · h:mm a');
    final own = s.ownUpi;
    return Scaffold(
      appBar: AppBar(title: const Text('Bank balance')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          FadeSlideIn(
            child: Text(
              'Type what each account has today, once. After that every bank SMS moves it, and an SMS '
              'that shows the balance sets it to the bank\'s exact figure. Your monthly budget does not change.',
              style: ts(13.5, 500, p.textDim, height: 1.45),
            ),
          ),
          const SizedBox(height: 14),
          if (list.isNotEmpty) FadeSlideIn(index: 1, child: const BankSummary()),
          if (list.isNotEmpty) ...[const SizedBox(height: 10), const FadeSlideIn(index: 2, child: _FreeSum())],
          if (list.isEmpty && s.plan.startBalance > 0)
            FadeSlideIn(
              index: 1,
              child: Panel(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'You gave ${rupees(s.plan.startBalance)} as your balance when you set up Hisaab.',
                        style: ts(13.5, 600, p.text),
                      ),
                    ),
                    TextButton(
                      onPressed: () => showAppSheet<void>(context, _BankSheet(paise: s.plan.startBalance)),
                      child: Text('Use it', style: ts(13.5, 750, p.accent)),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 10),
          for (var i = 0; i < list.length; i++)
            FadeSlideIn(
              index: i + 2,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Pressable(
                  scale: .98,
                  onTap: () => showAppSheet<void>(context, _BankSheet(name: list[i].name, paise: list[i].paise)),
                  child: Panel(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        IconBubble(icon: Icons.account_balance_rounded, color: p.sky),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                list[i].label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ts(15, 750, p.text),
                              ),
                              Text(
                                '${when.format(list[i].at)} · ${list[i].fromSms ? 'from bank SMS' : 'added up'}',
                                style: ts(12.5, 500, p.textDim),
                              ),
                            ],
                          ),
                        ),
                        Text(rupees(list[i].paise), style: ts(16, 800, p.text, tabular: true)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          AddButton(label: 'Add an account', onTap: () => showAppSheet<void>(context, const _BankSheet())),
          if (own.isNotEmpty) ...[
            const SizedBox(height: 22),
            Text('My own UPI IDs', style: ts(15, 750, p.text)),
            const SizedBox(height: 4),
            Text('Money sent here is a move between your accounts, never spending.', style: ts(12.5, 500, p.textDim)),
            const SizedBox(height: 8),
            for (final id in own)
              Panel(
                padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
                child: Row(
                  children: [
                    Expanded(child: Text(id, style: ts(14, 650, p.text))),
                    IconButton(
                      tooltip: 'Not mine',
                      icon: Icon(Icons.close_rounded, color: p.textDim),
                      onPressed: () => s.setOwnUpi(id, false),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// In bank · others' money · yours. Used on Home and on the Bank balance page.
class BankSummary extends StatelessWidget {
  const BankSummary({super.key, this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final bank = s.bankTotal;
    final theirs = s.theirsTotal;
    final yours = bank - theirs;
    final free = s.freeAfterEverything;
    Widget cell(String label, int paise, Color color) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: ts(12, 600, p.textDim)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              // Whole rupees at a glance; the Bank balance page shows the exact figure.
              '${paise < 0 ? '−' : ''}${rupees((paise.abs() / 100).round() * 100)}',
              style: ts(15, 750, color, tabular: true),
            ),
          ),
        ],
      ),
    );
    return Pressable(
      scale: .98,
      onTap: onTap,
      child: Panel(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                cell('In bank', bank, p.text),
                if (theirs > 0) cell("Others' money", theirs, p.textDim),
                if (theirs > 0) cell('Yours', yours, yours < 0 ? p.coral : p.mint),
                if (onTap != null) Icon(Icons.chevron_right_rounded, color: p.textFaint),
              ],
            ),
            if (s.owedTotal > 0 || s.youOweTotal > 0 || s.earmarked > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: 'Free after everything ', style: ts(12.5, 600, p.textDim)),
                      TextSpan(
                        text: '${free < 0 ? '−' : ''}${rupees((free.abs() / 100).round() * 100)}',
                        style: ts(12.5, 800, free < 0 ? p.coral : p.mint, tabular: true),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// "Free after everything", line by line: bank + coming back − you owe − set aside for bills.
class _FreeSum extends StatelessWidget {
  const _FreeSum();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    Widget line(String label, int paise, {bool minus = false, bool total = false}) => Padding(
      padding: EdgeInsets.only(top: total ? 8 : 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: ts(13.5, total ? 800 : 600, total ? p.text : p.textDim))),
          Text(
            '${minus && paise > 0 ? '− ' : (paise < 0 ? '− ' : '')}${rupees(paise.abs())}',
            style: ts(13.5, total ? 800 : 650, total ? (paise < 0 ? p.coral : p.mint) : p.text, tabular: true),
          ),
        ],
      ),
    );
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Free after everything', style: ts(14.5, 750, p.text)),
          line('In bank', s.bankTotal),
          line('Coming back to you', s.owedTotal),
          line('You owe (incl. their money with you)', s.youOweTotal, minus: true),
          line('Set aside for bills', s.earmarked, minus: true),
          Divider(color: p.line, height: 14),
          line('Free', s.freeAfterEverything, total: true),
        ],
      ),
    );
  }
}

class _BankSheet extends StatefulWidget {
  const _BankSheet({this.name, this.paise});
  final String? name;
  final int? paise;

  @override
  State<_BankSheet> createState() => _BankSheetState();
}

class _BankSheetState extends State<_BankSheet> {
  late final _name = TextEditingController(text: widget.name ?? '');
  late final _amount = TextEditingController(text: widget.paise == null ? '' : paiseToTyped(widget.paise!));

  /// Banks seen in your bank SMS first, then the banks the SMS reader knows, then Cash.
  late final Future<List<String>> _names = () async {
    final s = AppScope.read(context);
    final seen = [for (final r in await s.store.smsRecords()) bankLabel(r.sender)];
    final counts = <String, int>{};
    for (final n in seen) {
      counts[n] = (counts[n] ?? 0) + 1;
    }
    final mine = counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    return {...mine, ...knownBankSenders.values, 'Cash'}.toList();
  }();

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final p = context.pal;
    final ok = _name.text.trim().isNotEmpty && _amount.text.trim().isNotEmpty;
    final taken = s.banks.map((b) => b.name).toSet();
    return SheetScaffold(
      title: widget.name ?? 'Add an account',
      trailing: widget.name == null
          ? null
          : IconButton(
              tooltip: 'Remove',
              icon: Icon(Icons.delete_outline_rounded, color: p.textDim),
              onPressed: () async {
                await s.removeBank(widget.name!);
                if (context.mounted) Navigator.pop(context);
              },
            ),
      action: PrimaryButton(
        label: 'Save',
        onTap: !ok
            ? null
            : () async {
                await s.setBank(_name.text, parsePaise(_amount.text), oldName: widget.name);
                if (context.mounted) Navigator.pop(context);
              },
      ),
      children: [
        const FieldLabel('Bank'),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
          style: ts(16, 650, p.text),
          decoration: const InputDecoration(hintText: 'Bank name'),
        ),
        if (widget.name == null) ...[
          const SizedBox(height: 10),
          FutureBuilder<List<String>>(
            future: _names,
            builder: (_, snap) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final n in (snap.data ?? const <String>[]).where((n) => !taken.contains(n)).take(8))
                  PillChip(
                    dense: true,
                    label: n,
                    selected: _name.text.trim() == n,
                    onTap: () => setState(() => _name.text = n),
                  ),
              ],
            ),
          ),
        ],
        const FieldLabel('Balance right now'),
        MoneyField(controller: _amount, big: true, onChanged: (_) => setState(() {})),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            'Pick the bank name the SMS popup shows, so its SMS keep this up to date.',
            style: ts(12, 500, p.textFaint),
          ),
        ),
      ],
    );
  }
}
