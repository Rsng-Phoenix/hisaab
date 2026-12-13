// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/money.dart';
import '../../state/app_state.dart';
import '../../state/banks.dart';
import '../../state/owes.dart';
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
                              Text(list[i].label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, 750, p.text)),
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
        child: Row(
          children: [
            cell('In bank', bank, p.text),
            if (theirs > 0) cell("Others' money", theirs, p.textDim),
            if (theirs > 0) cell('Yours', yours, yours < 0 ? p.coral : p.mint),
            if (onTap != null) Icon(Icons.chevron_right_rounded, color: p.textFaint),
          ],
        ),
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

  /// Banks the SMS reader knows, for one-tap names.
  static const _common = ['Bank of Baroda', 'Bank of India', 'ICICI Bank', 'SBI', 'HDFC Bank', 'Cash'];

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
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final n in _common.where((n) => !taken.contains(n)))
                PillChip(
                  dense: true,
                  label: n,
                  selected: _name.text.trim() == n,
                  onTap: () => setState(() => _name.text = n),
                ),
            ],
          ),
        ],
        const FieldLabel('Balance right now'),
        MoneyField(controller: _amount, big: true, onChanged: (_) => setState(() {})),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            'Use the name the SMS popup shows (like "Bank of Baroda") so its SMS keep it up to date.',
            style: ts(12, 500, p.textFaint),
          ),
        ),
      ],
    );
  }
}
