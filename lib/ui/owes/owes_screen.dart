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
import 'split_import.dart';

/// Owes me: per person, what they owe you, their money you keep, and money of theirs you will
/// return. Payments marked "For someone" / "From someone" land here and never count as yours.
class OwesScreen extends StatelessWidget {
  const OwesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final list = s.owes.where((o) => !o.empty).toList();
    final theirs = s.theirsTotal;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(child: Text('Owes me', style: ts(26, 800, p.text))),
                    if (s.owedTotal > 0) Text(rupees(s.owedTotal), style: ts(22, 800, p.mint, tabular: true)),
                  ],
                ),
                if (theirs > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      "Others' money with you ${rupees(theirs)}",
                      style: ts(13.5, 650, p.textDim, tabular: true),
                    ),
                  ),
              ],
            ),
          ),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40, bottom: 20),
              child: EmptyState(
                icon: Icon(Icons.handshake_rounded, size: 44, color: p.mint),
                title: 'Nobody owes you',
                body:
                    'Paid for someone? Tap "For someone" on the bank popup, or note it here. '
                    'Their part never counts as your spending.',
              ),
            ),
          for (var i = 0; i < list.length; i++)
            FadeSlideIn(
              index: i,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _PersonCard(o: list[i]),
              ),
            ),
          const SizedBox(height: 8),
          AddButton(label: 'Someone owes me', onTap: () => showOweSheet(context)),
          const SizedBox(height: 8),
          Pressable(
            scale: .98,
            onTap: () => importSplitScreenshots(context),
            child: Panel(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Row(
                children: [
                  Icon(Icons.document_scanner_rounded, color: p.accent),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Update from screenshots', style: ts(15, 700, p.text)),
                        Text(
                          'PhonePe group balances and similar · read on your phone',
                          style: ts(12.5, 500, p.textDim),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: p.textFaint),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PersonCard extends StatelessWidget {
  const _PersonCard({required this.o});
  final Owe o;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final p = context.pal;
    Widget line(String label, int paise, Color color) => Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: ts(13, 600, p.textDim))),
          Text(rupees(paise), style: ts(15, 800, color, tabular: true)),
        ],
      ),
    );
    return Pressable(
      scale: .98,
      onTap: () => showOweSheet(context, editing: o),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(o.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(16, 750, p.text)),
                ),
                if (o.paise > 0)
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: () async {
                      final before = await s.settleOwe(o.id);
                      if (before != null && context.mounted) {
                        toast(
                          context,
                          '${o.name} paid back ${rupees(o.paise)}',
                          action: 'Undo',
                          onAction: () => s.restoreOwe(before),
                        );
                      }
                    },
                    child: Text('Paid back', style: ts(13, 750, p.accent)),
                  ),
              ],
            ),
            if (o.paise > 0) line('Owes you', o.paise, p.mint),
            if (o.held > 0) line('Their money with you', o.held, p.text),
            if (o.back > 0) line('You borrowed · to return', o.back, p.amber),
          ],
        ),
      ),
    );
  }
}

/// Add someone, or change a person's amounts and see what changed them.
Future<void> showOweSheet(BuildContext context, {Owe? editing}) =>
    showAppSheet<void>(context, _OweSheet(editing: editing));

class _OweSheet extends StatefulWidget {
  const _OweSheet({this.editing});
  final Owe? editing;

  @override
  State<_OweSheet> createState() => _OweSheetState();
}

class _OweSheetState extends State<_OweSheet> {
  Owe? get _o => widget.editing;
  late final _name = TextEditingController(text: _o?.name ?? '');
  late final _amount = TextEditingController(text: _typed(_o?.paise));
  late final _held = TextEditingController(text: _typed(_o?.held));
  late final _back = TextEditingController(text: _typed(_o?.back));
  late var _more = (_o?.held ?? 0) > 0 || (_o?.back ?? 0) > 0;

  static String _typed(int? paise) => paise == null || paise == 0 ? '' : paiseToTyped(paise);

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _held.dispose();
    _back.dispose();
    super.dispose();
  }

  int get _sum => parsePaise(_amount.text) + parsePaise(_held.text) + parsePaise(_back.text);

  /// A new note needs an amount; an existing one may go to zero everywhere (settled).
  bool get _ready => _name.text.trim().isNotEmpty && (_o != null || _sum > 0);

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final p = context.pal;
    final names = s.oweNames.where((n) => n != _o?.name).take(8).toList();
    final day = DateFormat('d MMM');
    final moves = (_o?.moves ?? const <OweMove>[]).reversed.take(12).toList();
    return SheetScaffold(
      title: _o == null ? 'Someone owes me' : _o!.name,
      trailing: _o == null
          ? null
          : IconButton(
              tooltip: 'Remove',
              icon: Icon(Icons.delete_outline_rounded, color: p.textDim),
              onPressed: () async {
                final o = _o!;
                await s.removeOwe(o.id);
                if (context.mounted) {
                  Navigator.pop(context);
                  toast(context, '${o.name} removed', action: 'Undo', onAction: () => s.restoreOwe(o));
                }
              },
            ),
      action: PrimaryButton(
        label: 'Save',
        onTap: !_ready
            ? null
            : () async {
                if (_o == null && !_more) {
                  await s.saveOwe(name: _name.text, paise: parsePaise(_amount.text));
                } else {
                  await s.setOwe(
                    id: _o?.id,
                    name: _name.text,
                    paise: parsePaise(_amount.text),
                    held: parsePaise(_held.text),
                    back: parsePaise(_back.text),
                  );
                }
                if (context.mounted) Navigator.pop(context);
              },
      ),
      children: [
        const FieldLabel('Who'),
        TextField(
          controller: _name,
          autofocus: _o == null,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
          style: ts(16, 650, p.text),
          decoration: const InputDecoration(hintText: 'Name'),
        ),
        if (names.isNotEmpty && _o == null) ...[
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
        FieldLabel(_o == null ? 'How much' : 'Owes you'),
        MoneyField(controller: _amount, big: !_more, onChanged: (_) => setState(() {})),
        if (_o == null && !_more)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('Same name again adds to what they already owe.', style: ts(12, 500, p.textFaint)),
          ),
        if (!_more)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _more = true),
              child: Text('I keep their money / borrowed from them', style: ts(13, 700, p.accent)),
            ),
          )
        else ...[
          const FieldLabel('Their money with you'),
          MoneyField(controller: _held, onChanged: (_) => setState(() {})),
          const FieldLabel('You borrowed · to return'),
          MoneyField(controller: _back, onChanged: (_) => setState(() {})),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Paying for them comes out of what you borrowed first, then out of their money.',
              style: ts(12, 500, p.textFaint),
            ),
          ),
        ],
        if (moves.isNotEmpty) ...[
          const FieldLabel('What changed it'),
          for (final m in moves)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  SizedBox(width: 56, child: Text(day.format(m.at), style: ts(12.5, 600, p.textDim))),
                  Expanded(
                    child: Text(m.what, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13.5, 600, p.text)),
                  ),
                  Text(rupees(m.size), style: ts(13.5, 700, p.textDim, tabular: true)),
                ],
              ),
            ),
        ],
      ],
    );
  }
}
