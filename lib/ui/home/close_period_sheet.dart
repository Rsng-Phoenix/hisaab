// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/money.dart';
import '../../logic/period.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// Recap of a finished period + "start fresh": choose what happens to the money left over.
Future<void> showClosePeriod(BuildContext context, Period p) => showAppSheet(context, _CloseSheet(period: p));

class _CloseSheet extends StatefulWidget {
  const _CloseSheet({required this.period});
  final Period period;

  @override
  State<_CloseSheet> createState() => _CloseSheetState();
}

class _CloseSheetState extends State<_CloseSheet> {
  // Nothing moves unless you choose it.
  String _action = 'none';

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final pic = s.picture(widget.period);
    final left = pic.left;
    final top = s.byCategory(widget.period).take(3).toList();
    final good = left >= 0;

    Widget row(String label, int v, Color c) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: ts(14, 600, p.textDim))),
          Text(rupees(v), style: ts(14.5, 700, p.text, tabular: true)),
        ],
      ),
    );

    Widget option(String id, IconData icon, String title, String sub) {
      final on = _action == id;
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Pressable(
          onTap: () => setState(() => _action = id),
          child: AnimatedContainer(
            duration: context.motion(200),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: on ? p.mint.withValues(alpha: .10) : p.surface2,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: on ? p.mint : Colors.transparent, width: 1.3),
            ),
            child: Row(
              children: [
                Icon(icon, color: on ? p.mint : p.textDim),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: ts(14.5, 700, p.text)),
                      Text(sub, style: ts(12.5, 500, p.textDim)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return SheetScaffold(
      title: '${widget.period.label} recap',
      action: PrimaryButton(
        label: 'Close & start fresh',
        icon: Icons.lock_rounded,
        onTap: () async {
          HapticFeedback.mediumImpact();
          await s.closePeriod(widget.period, _action);
          if (context.mounted) {
            Navigator.pop(context);
            toast(context, '${widget.period.label} closed · kept safe in your ledger');
          }
        },
      ),
      children: [
        Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: .6, end: 1),
            duration: context.motion(600),
            curve: Curves.elasticOut,
            builder: (_, v, c) => Transform.scale(scale: v, child: c),
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: (good ? p.mint : p.coral).withValues(alpha: .15),
                shape: BoxShape.circle,
              ),
              child: Icon(
                good ? Icons.emoji_events_rounded : Icons.trending_down_rounded,
                color: good ? p.mint : p.coral,
                size: 36,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: Text(
            good ? 'You finished with ${rupees(left)} to spare' : 'You went over by ${rupees(-left)}',
            textAlign: TextAlign.center,
            style: ts(18, 800, p.text),
          ),
        ),
        const SizedBox(height: 14),
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Column(
            children: [
              row('Money in', pic.moneyIn, p.mint),
              row('Bills & set-asides', pic.committed, p.amber),
              row('Spent', pic.spent, p.coral),
              row('Saved', pic.savingsBucket, p.sky),
            ],
          ),
        ),
        if (top.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text('Most went on ${top.map((e) => e.key).join(', ')}.', style: ts(13, 600, p.textDim)),
        ],
        const FieldLabel('Money left over'),
        if (good) ...[
          option('carry', Icons.redo_rounded, 'Carry it into next month', 'Adds ${rupees(left)} to next month'),
          option('save', Icons.savings_rounded, 'Move it to savings', 'Logged as saved this month'),
          option('none', Icons.do_not_disturb_on_outlined, 'Just close it', 'Next month starts from your income only'),
        ] else ...[
          option('carry', Icons.redo_rounded, 'Take it from next month', 'Next month starts ${rupees(-left)} lower'),
          option('none', Icons.do_not_disturb_on_outlined, 'Just close it', 'Next month starts from your income only'),
        ],
        const SizedBox(height: 4),
        Text(
          'Closing locks this recap. Every entry stays in the ledger and can still be viewed.',
          style: ts(12, 500, p.textFaint, height: 1.4),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
