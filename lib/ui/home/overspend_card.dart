// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/money.dart';
import '../../logic/overspend.dart';
import '../../logic/plan_math.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// Home card: how many days went past their safe amount this month, and where the month stands.
/// Tap for the full log.
class OverspendCard extends StatelessWidget {
  const OverspendCard({super.key, required this.pic});
  final MonthPicture pic;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final log = OverspendLog(pic.dayChecks);
    final daysOver = log.count > 0;
    return Pressable(
      onTap: () => showOverspendLog(context),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(18, 14, 14, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text('Daily budget', style: ts(14.5, 700, p.text))),
                MonthBadge(left: pic.left),
                Icon(Icons.chevron_right_rounded, color: p.textFaint),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              daysOver
                  ? 'Over on ${log.count} of ${log.measured} days · ${rupees(log.totalOver)} extra'
                  : 'No day over its safe amount so far',
              style: ts(12.5, 600, daysOver ? p.coral : p.textDim, tabular: true),
            ),
            const SizedBox(height: 12),
            DayStrip(pic: pic, checks: log.checks),
          ],
        ),
      ),
    );
  }
}

/// "Month over ₹10,277" in coral or "Month on track" in mint: the month as a whole.
class MonthBadge extends StatelessWidget {
  const MonthBadge({super.key, required this.left});
  final int left;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final over = left < 0;
    final c = over ? p.coral : p.mint;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(color: c.withValues(alpha: .13), borderRadius: BorderRadius.circular(10)),
      child: Text(over ? 'Month over ${rupees(-left)}' : 'Month on track', style: ts(11.5, 750, c, tabular: true)),
    );
  }
}

/// One bar per day of the period: coral = over its safe amount, mint = within, grey = still to come.
class DayStrip extends StatelessWidget {
  const DayStrip({super.key, required this.pic, required this.checks});
  final MonthPicture pic;
  final List<DayCheck> checks;

  static const _height = 22.0;
  static const _gap = 2.0;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      label: '${checks.where((c) => c.isOver).length} of ${checks.length} days over their safe amount',
      child: ExcludeSemantics(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: context.motion(1100),
          curve: Curves.linear,
          // Fixed height: the spring overshoot never pushes the card's layout around.
          builder: (_, v, _) => SizedBox(
            height: _height + 3,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < pic.daysTotal; i++) ...[
                  if (i > 0) const SizedBox(width: _gap),
                  Expanded(child: _bar(p, i, v)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bar(Palette p, int i, double v) {
    final measured = i < checks.length;
    final c = measured ? checks[i] : null;
    final color = c == null
        ? p.surface2
        : c.isOver
        ? p.coral
        : (c.spent == 0 ? p.mint.withValues(alpha: .3) : p.mint.withValues(alpha: .75));
    final isToday = pic.current && i == pic.today;
    // Bars spring up one after another, left to right, like a wave.
    final t = kSpringPop.transform(((v * (pic.daysTotal + 6) - i) / 6).clamp(0.0, 1.0));
    final h = (isToday ? _height : _height * .72) * (measured ? (.2 + .8 * t) : 1);
    return Container(
      height: h,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(3),
        border: isToday ? Border.all(color: p.text.withValues(alpha: .6), width: 1) : null,
      ),
    );
  }
}

Future<void> showOverspendLog(BuildContext context) => showAppSheet(context, const _OverspendSheet());

class _OverspendSheet extends StatelessWidget {
  const _OverspendSheet();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final pic = s.picture(s.currentPeriod);
    final log = OverspendLog(pic.dayChecks);
    final months = s.monthOutcomes();
    final day = DateFormat('EEE, d MMM');

    Widget stat(String label, String value, Color c) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: c.withValues(alpha: .10), borderRadius: BorderRadius.circular(18)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: ts(12.5, 700, c)),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: ts(20, 800, p.text, tabular: true)),
            ),
          ],
        ),
      ),
    );

    final daysColor = log.count > 0 ? p.coral : p.mint;
    return SheetScaffold(
      title: 'Overspend log',
      children: [
        Row(
          children: [
            stat('Days over', '${log.count} of ${log.measured}', daysColor),
            const SizedBox(width: 10),
            stat('Extra spent', rupees(log.totalOver), daysColor),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'A day is over when your own spending passes that day\'s safe amount. '
          'Deposits lower the safe amount instead, since they come back.',
          style: ts(12, 500, p.textFaint, height: 1.4),
        ),
        const FieldLabel('This month'),
        if (log.overDays.isEmpty)
          _Empty(text: 'No day has gone over its safe amount yet.')
        else
          for (var i = 0; i < log.overDays.length; i++)
            FadeSlideIn(
              index: i,
              child: _Row(
                title: day.format(log.overDays[i].day),
                sub: 'Spent ${rupees(log.overDays[i].spent)} · safe ${rupees(log.overDays[i].safe)}',
                value: '+${rupees(log.overDays[i].over)}',
                color: p.coral,
              ),
            ),
        const FieldLabel('Months'),
        if (months.isEmpty)
          _Empty(text: 'Months show up here once you log money.')
        else
          for (final m in months)
            _Row(
              title: m.label,
              sub: m.current ? 'So far' : (m.isOver ? 'Went over' : 'Finished within'),
              value: m.isOver ? 'Over ${rupees(m.overBy)}' : 'Left ${rupees(m.left)}',
              color: m.isOver ? p.coral : p.mint,
            ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.title, required this.sub, required this.value, required this.color});
  final String title;
  final String sub;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 30,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ts(14, 700, p.text)),
                Text(sub, style: ts(12, 600, p.textDim, tabular: true)),
              ],
            ),
          ),
          Text(value, style: ts(14, 800, color, tabular: true)),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Text(text, style: ts(13, 600, context.pal.textDim)),
  );
}
