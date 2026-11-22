// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/categories.dart';
import '../../data/money.dart';
import '../../logic/period.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../entry/entry_detail.dart';
import '../settings/settings_screen.dart';
import '../widgets/brand.dart';
import '../widgets/common.dart';
import '../widgets/entry_tile.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onSeeAll});
  final VoidCallback onSeeAll;

  String _greeting(DateTime t) {
    if (t.hour < 5) return 'Up late';
    if (t.hour < 12) return 'Good morning';
    if (t.hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = context.pal;
    final now = state.now();
    final period = state.currentPeriod;
    final t = state.totals(period);
    final recent = state.entries.where((e) => !e.voided).take(3).toList();
    final next = state.nextUp;
    final name = state.profile.name.trim();

    return CustomScrollView(
      slivers: [
        SliverSafeArea(
          bottom: false,
          sliver: SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            sliver: SliverList.list(
              children: [
                FadeSlideIn(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name.isEmpty ? _greeting(now) : '${_greeting(now)},', style: ts(14, 600, p.textDim)),
                            if (name.isNotEmpty)
                              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(24, 800, p.text)),
                          ],
                        ),
                      ),
                      _PeriodPill(label: period.label, daysLeft: period.daysLeft(now)),
                      const SizedBox(width: 10),
                      Pressable(
                        onTap: () =>
                            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
                        child: Hero(
                          tag: 'avatar',
                          child: Container(
                            width: 42,
                            height: 42,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: p.surface2,
                              border: Border.all(color: p.line),
                            ),
                            child: name.isEmpty
                                ? Icon(Icons.person_rounded, color: p.textDim, size: 22)
                                : Text(name.characters.first.toUpperCase(), style: ts(17, 800, p.mint)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                FadeSlideIn(
                  index: 1,
                  child: _HeroCard(totals: t, daysLeft: period.daysLeft(now)),
                ),
                const SizedBox(height: 14),
                FadeSlideIn(
                  index: 2,
                  child: next == null
                      ? _NextUpEmpty()
                      : Pressable(
                          onTap: () => showEntryDetail(context, next),
                          child: Panel(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                IconBubble(icon: Icons.notifications_active_rounded, color: p.violet),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Next up', style: ts(12, 700, p.violet, spacing: .4)),
                                      const SizedBox(height: 2),
                                      Text(
                                        next.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: ts(15, 700, p.text),
                                      ),
                                      Text(
                                        DateFormat('EEE d MMM · h:mm a').format(next.remindAt!),
                                        style: ts(12.5, 500, p.textDim),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(rupees(next.paise), style: ts(15, 750, p.text, tabular: true)),
                              ],
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: 22),
                FadeSlideIn(
                  index: 3,
                  child: SectionTitle('Recent', action: recent.isEmpty ? null : 'See all', onAction: onSeeAll),
                ),
              ],
            ),
          ),
        ),
        if (recent.isEmpty)
          SliverToBoxAdapter(
            child: FadeSlideIn(
              index: 4,
              child: EmptyState(
                icon: const HisaabLogo(size: 64, animate: true),
                title: 'Your ledger starts here',
                body: 'Tap + to log what you spent.\nIt comes off this month\'s money right away.',
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            sliver: SliverList.builder(
              itemCount: recent.length,
              itemBuilder: (_, i) => FadeSlideIn(
                key: ValueKey(recent[i].gid),
                index: 4 + i,
                child: EntryTile(
                  entry: recent[i],
                  showDate: true,
                  highlight: recent[i].gid == state.lastSavedGid,
                  onTap: () => showEntryDetail(context, recent[i]),
                ),
              ),
            ),
          ),
        if (state.byCategory(period).isNotEmpty) ...[
          const SliverToBoxAdapter(child: SizedBox(height: 18)),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(
              child: FadeSlideIn(index: 8, child: _TopCategories(period: period)),
            ),
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 120)),
      ],
    );
  }
}

class _PeriodPill extends StatelessWidget {
  const _PeriodPill({required this.label, required this.daysLeft});
  final String label;
  final int daysLeft;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 160),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(14)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, 700, p.text)),
            Text('$daysLeft days left', style: ts(11, 600, p.textDim)),
          ],
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.totals, required this.daysLeft});
  final PeriodTotals totals;
  final int daysLeft;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = totals;
    final over = t.left < 0;
    final perDay = daysLeft > 0 && t.left > 0 ? (t.left ~/ daysLeft) ~/ 100 * 100 : 0;
    final noIncome = t.available == 0;

    Widget ring(double size) => MoneyRing(
      size: size,
      width: size * .087,
      track: p.surface2,
      segments: [
        RingSegment(t.spent.toDouble(), p.coral),
        RingSegment(t.moved.toDouble(), p.sky),
        RingSegment(t.left > 0 ? t.left.toDouble() : 0, p.mint),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            noIncome ? '—' : '${t.available == 0 ? 0 : ((t.spent * 100) / t.available).round()}%',
            style: ts(size * .17, 800, p.text, tabular: true),
          ),
          Text('used', style: ts(12, 600, p.textDim)),
        ],
      ),
    );

    final numbers = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(over ? 'Over budget by' : 'Left to spend', style: ts(13, 650, over ? p.coral : p.textDim)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: CountUpMoney(t.left.abs(), style: ts(32, 800, over ? p.coral : p.text, tabular: true, spacing: -.5)),
        ),
        if (perDay > 0) Text('≈ ${rupees(perDay)} a day', style: ts(12.5, 600, p.mint)),
        const SizedBox(height: 14),
        _Legend(color: p.coral, label: 'Spent', value: t.spent),
        _Legend(color: p.sky, label: 'Saved', value: t.moved),
        _Legend(color: p.mint, label: 'Money in', value: t.available),
      ],
    );

    return Panel(
      padding: const EdgeInsets.all(18),
      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [p.surface2, p.surface]),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = (box.maxWidth * .44).clamp(112.0, 150.0);
          return Row(
            children: [
              ring(size),
              SizedBox(width: box.maxWidth < 320 ? 12 : 18),
              Expanded(child: numbers),
            ],
          );
        },
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label, required this.value});
  final Color color;
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: ts(12.5, 600, p.textDim))),
          Text(rupeesShort(value), style: ts(12.5, 750, p.text, tabular: true)),
        ],
      ),
    );
  }
}

class _NextUpEmpty extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          IconBubble(icon: Icons.event_available_rounded, color: p.textDim),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Nothing coming up', style: ts(14.5, 700, p.text)),
                Text('Add a reminder from any entry', style: ts(12.5, 500, p.textDim)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Where the money went this period: top categories as animated bars.
class _TopCategories extends StatelessWidget {
  const _TopCategories({required this.period});
  final Period period;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = context.pal;
    final rows = state.byCategory(period).take(4).toList();
    final max = rows.first.value;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Where it went', style: ts(15, 700, p.text)),
          const SizedBox(height: 12),
          for (final r in rows) ...[
            Row(
              children: [
                Icon(categoryNamed(r.key).icon, size: 16, color: categoryNamed(r.key).color),
                const SizedBox(width: 8),
                Expanded(child: Text(r.key, style: ts(13, 650, p.text))),
                Text(rupees(r.value), style: ts(13, 700, p.text, tabular: true)),
              ],
            ),
            const SizedBox(height: 6),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: r.value / max),
              duration: context.motion(800),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: v,
                  minHeight: 6,
                  backgroundColor: p.surface2,
                  color: categoryNamed(r.key).color,
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}
