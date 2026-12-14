// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import '../../data/money.dart';
import '../../data/plan_models.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// "This month: set aside ₹590 · Done · Part" for a bill you save up for.
/// Not ticked by salary day = missed: the rest is spread over the months left.
class AsideTick extends StatelessWidget {
  const AsideTick({super.key, required this.item, this.showMissed = true});
  final PlanItem item;

  /// Adds "₹834 missed before, spread over the months left" under it.
  final bool showMissed;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final share = s.shareNowOf(item);
    if (share <= 0) return const SizedBox.shrink();
    final put = s.asideIn(item);
    final done = put >= share;
    final missed = showMissed ? s.missedOf(item) : 0;
    final row = Row(
      children: [
        Expanded(
          child: Text(
            done
                ? 'Set aside ${rupees(put)} this month'
                : put > 0
                ? '${rupees(put)} of ${rupees(share)} set aside this month'
                : 'Set aside ${rupees(share)} this month?',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ts(12.5, 650, done ? p.mint : p.text),
          ),
        ),
        const SizedBox(width: 8),
        if (done)
          PillChip(
            dense: true,
            icon: Icons.check_rounded,
            label: 'Done',
            selected: true,
            onTap: () => showAppSheet<void>(context, AsideSheet(item: item)),
          )
        else ...[
          PillChip(
            dense: true,
            label: 'Done',
            onTap: () async {
              await s.setAside(item, share);
              if (context.mounted) toast(context, '${item.name}: ${rupees(share)} set aside');
            },
          ),
          const SizedBox(width: 6),
          PillChip(
            dense: true,
            label: 'Part',
            onTap: () => showAppSheet<void>(context, AsideSheet(item: item)),
          ),
        ],
      ],
    );
    if (missed <= 0) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        row,
        const SizedBox(height: 4),
        Text(
          '${rupees(missed)} missed before, ${s.missedToDue ? 'added to the month it is due' : 'spread over the months left'}',
          style: ts(12, 600, p.amber),
        ),
      ],
    );
  }
}

/// Type how much was really set aside this month (0 = none).
class AsideSheet extends StatefulWidget {
  const AsideSheet({super.key, required this.item});
  final PlanItem item;

  @override
  State<AsideSheet> createState() => _AsideSheetState();
}

class _AsideSheetState extends State<AsideSheet> {
  late final _amount = TextEditingController(
    text: () {
      final put = AppScope.read(context).asideIn(widget.item);
      return put > 0 ? paiseToTyped(put) : '';
    }(),
  );

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final p = context.pal;
    final share = s.shareNowOf(widget.item);
    final typed = _amount.text.trim().isEmpty ? 0 : parsePaise(_amount.text);
    final short = share - typed;
    return SheetScaffold(
      title: 'Set aside for ${widget.item.name}',
      action: PrimaryButton(
        label: 'Save',
        onTap: () async {
          await s.setAside(widget.item, typed);
          if (context.mounted) Navigator.pop(context);
        },
      ),
      children: [
        Text('This month needs ${rupees(share)}.', style: ts(14, 600, p.textDim)),
        const FieldLabel('Really set aside this month'),
        MoneyField(controller: _amount, big: true, onChanged: (_) => setState(() {})),
        const SizedBox(height: 12),
        Text(
          short > 0
              ? '${rupees(short)} short: it moves to the next months, before the bill is due.'
              : 'Full amount for this month.',
          style: ts(13, 650, short > 0 ? p.amber : p.mint),
        ),
      ],
    );
  }
}
