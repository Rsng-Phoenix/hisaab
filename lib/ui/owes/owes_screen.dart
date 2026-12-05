// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/money.dart';
import '../../data/owe.dart';
import '../../state/app_state.dart';
import '../../state/owes.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../plan/upcoming_tab.dart' show AddButton;
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// Owes me: who owes you how much, to remember. Notes only: nothing here changes your budget.
class OwesScreen extends StatelessWidget {
  const OwesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final list = s.owes;
    final day = DateFormat('d MMM');
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: Text('Owes me', style: ts(26, 800, p.text))),
                if (list.isNotEmpty) Text(rupees(s.owedTotal), style: ts(22, 800, p.mint, tabular: true)),
              ],
            ),
          ),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40, bottom: 20),
              child: EmptyState(
                icon: Icon(Icons.handshake_rounded, size: 44, color: p.mint),
                title: 'Nobody owes you',
                body: 'Note who owes you how much, so you remember to ask. It does not change your budget.',
              ),
            ),
          for (var i = 0; i < list.length; i++)
            FadeSlideIn(
              index: i,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Pressable(
                  scale: .98,
                  onTap: () => showOweSheet(context, editing: list[i]),
                  child: Panel(
                    padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                list[i].name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ts(16, 750, p.text),
                              ),
                              Text(day.format(list[i].at), style: ts(12.5, 550, p.textDim)),
                            ],
                          ),
                        ),
                        Text(rupees(list[i].paise), style: ts(17, 800, p.mint, tabular: true)),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () async {
                            final o = list[i];
                            await s.removeOwe(o.id);
                            if (context.mounted) {
                              toast(
                                context,
                                '${o.name} paid back ${rupees(o.paise)}',
                                action: 'Undo',
                                onAction: () => s.saveOwe(name: o.name, paise: o.paise),
                              );
                            }
                          },
                          child: Text('Paid back', style: ts(13, 750, p.accent)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          AddButton(label: 'Someone owes me', onTap: () => showOweSheet(context)),
        ],
      ),
    );
  }
}

/// Add a name + amount, or change the amount of an existing one.
Future<void> showOweSheet(BuildContext context, {Owe? editing}) =>
    showAppSheet<void>(context, _OweSheet(editing: editing));

class _OweSheet extends StatefulWidget {
  const _OweSheet({this.editing});
  final Owe? editing;

  @override
  State<_OweSheet> createState() => _OweSheetState();
}

class _OweSheetState extends State<_OweSheet> {
  late final _name = TextEditingController(text: widget.editing?.name ?? '');
  late final _amount = TextEditingController(text: widget.editing == null ? '' : paiseToTyped(widget.editing!.paise));

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  bool get _ready => _name.text.trim().isNotEmpty && parsePaise(_amount.text) > 0;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final p = context.pal;
    final names = s.oweNames.where((n) => n != widget.editing?.name).take(8).toList();
    return SheetScaffold(
      title: widget.editing == null ? 'Someone owes me' : widget.editing!.name,
      action: PrimaryButton(
        label: 'Save',
        onTap: !_ready
            ? null
            : () async {
                await s.saveOwe(id: widget.editing?.id, name: _name.text, paise: parsePaise(_amount.text));
                if (context.mounted) Navigator.pop(context);
              },
      ),
      children: [
        const FieldLabel('Who'),
        TextField(
          controller: _name,
          autofocus: widget.editing == null,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
          style: ts(16, 650, p.text),
          decoration: const InputDecoration(hintText: 'Name'),
        ),
        if (names.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final n in names)
                PillChip(
                  dense: true,
                  label: n,
                  selected: _name.text.trim() == n,
                  onTap: () => setState(() => _name.text = n),
                ),
            ],
          ),
        ],
        const FieldLabel('How much'),
        MoneyField(controller: _amount, big: true, onChanged: (_) => setState(() {})),
        if (widget.editing == null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('Same name again adds to what they already owe.', style: ts(12, 500, p.textFaint)),
          ),
      ],
    );
  }
}
