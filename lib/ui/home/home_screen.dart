// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/categories.dart';
import '../../data/money.dart';
import '../../data/plan_icons.dart';
import '../../data/plan_models.dart';
import '../../logic/breakdown.dart';
import '../../logic/period.dart';
import '../../logic/plan_math.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../breakdown/breakdown_view.dart';
import '../entry/entry_detail.dart';
import '../plan/plan_item_sheet.dart';
import '../settings/settings_screen.dart';
import '../widgets/brand.dart';
import '../widgets/common.dart';
import '../widgets/entry_tile.dart';
import '../widgets/fields.dart';
import 'close_period_sheet.dart';
import 'import_banner.dart';
import 'overspend_card.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onSeeAll, this.onPeople});
  final VoidCallback onSeeAll;
  final VoidCallback? onPeople;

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
    final pic = state.picture(period);
    final recent = state.entries.where((e) => !e.voided).take(3).toList();
    final next = state.nextUp;
    final toClose = state.periodToClose;
    final shortcuts = state.plan.shortcuts;
    final name = state.profile.name.trim();
    var i = 0;

    return CustomScrollView(
      slivers: [
        SliverSafeArea(
          bottom: false,
          sliver: SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            sliver: SliverList.list(
              children: [
                FadeSlideIn(
                  index: i++,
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
                      _PeriodPill(period: period, daysLeft: period.daysLeft(now)),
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
                                : Text(name.characters.first.toUpperCase(), style: ts(17, 800, p.accent)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const ImportBanner(),
                if (toClose != null) ...[
                  const SizedBox(height: 14),
                  FadeSlideIn(
                    index: i++,
                    child: _CloseCard(period: toClose),
                  ),
                ],
                const SizedBox(height: 16),
                FadeSlideIn(
                  index: i++,
                  child: _HeroCard(pic: pic, period: period),
                ),
                if (shortcuts.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  FadeSlideIn(
                    index: i++,
                    child: _QuickAdd(shortcuts: shortcuts),
                  ),
                ],
                if (state.entries.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  FadeSlideIn(
                    index: i++,
                    child: OverspendCard(pic: pic),
                  ),
                ],
                const SizedBox(height: 12),
                FadeSlideIn(
                  index: i++,
                  child: next == null ? const _NextUpEmpty() : _NextUpCard(next: next),
                ),
                if (state.youGet != 0 || state.youOwe != 0) ...[
                  const SizedBox(height: 10),
                  FadeSlideIn(
                    index: i++,
                    child: _PeopleLine(get: state.youGet, owe: state.youOwe, onTap: onPeople),
                  ),
                ],
                const SizedBox(height: 22),
                FadeSlideIn(
                  index: i++,
                  child: SectionTitle('Recent', action: recent.isEmpty ? null : 'See all', onAction: onSeeAll),
                ),
              ],
            ),
          ),
        ),
        if (recent.isEmpty)
          SliverToBoxAdapter(
            child: FadeSlideIn(
              index: i + 1,
              child: const EmptyState(
                icon: HisaabLogo(size: 64, animate: true),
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
              itemBuilder: (_, k) => FadeSlideIn(
                key: ValueKey(recent[k].gid),
                index: i + 1 + k,
                child: EntryTile(
                  entry: recent[k],
                  showDate: true,
                  highlight: recent[k].gid == state.lastSavedGid,
                  onTap: () => showEntryDetail(context, recent[k]),
                ),
              ),
            ),
          ),
        if (state.byCategory(period).isNotEmpty) ...[
          const SliverToBoxAdapter(child: SizedBox(height: 18)),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(
              child: FadeSlideIn(
                index: i + 5,
                child: _TopCategories(period: period),
              ),
            ),
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 120)),
      ],
    );
  }
}

class _PeriodPill extends StatelessWidget {
  const _PeriodPill({required this.period, required this.daysLeft});
  final Period period;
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
            Text(period.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, 700, p.text)),
            Text('$daysLeft ${daysLeft == 1 ? 'day' : 'days'} left', style: ts(11, 600, p.textDim)),
          ],
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.pic, required this.period});
  final MonthPicture pic;
  final Period period;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final over = pic.left < 0;
    // Share of this month's money still free (the same "Left to spend" as Plan > Budget).
    final leftPct = pic.moneyIn <= 0 ? null : ((pic.left * 100) / pic.moneyIn).round().clamp(-999, 100);

    Widget ring(double size) => MoneyRing(
      size: size,
      width: size * .087,
      track: p.surface2,
      segments: [
        RingSegment(pic.spent.toDouble(), p.coral),
        RingSegment(pic.committed.toDouble(), p.amber),
        RingSegment(pic.savingsBucket.toDouble(), p.sky),
        RingSegment((pic.withPeople > 0 ? pic.withPeople : 0).toDouble() + pic.deposits, p.violet),
        RingSegment(pic.left > 0 ? pic.left.toDouble() : 0, p.mint),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            leftPct == null ? '—' : '${leftPct < 0 ? 0 : leftPct}%',
            style: ts(size * .17, 800, (leftPct ?? 1) <= 0 ? p.coral : p.text, tabular: true),
          ),
          Text('left', style: ts(11.5, 600, p.textDim)),
        ],
      ),
    );

    final numbers = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(over ? 'Over by' : 'Left to spend', style: ts(13, 650, over ? p.coral : p.textDim)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: CountUpMoney(pic.left.abs(), style: ts(30, 800, over ? p.coral : p.text, tabular: true, spacing: -.5)),
        ),
        const SizedBox(height: 10),
        // The whole sum, so "left" (or "over") can be checked at a glance: in, minus each way it went out.
        // Tap any line to see what is inside it.
        _Legend(line: Line.moneyIn, value: pic.moneyIn, period: period),
        _Legend(line: Line.spent, value: pic.spent, period: period),
        _Legend(line: Line.committed, value: pic.committed, period: period),
        if (pic.savingsBucket > 0) _Legend(line: Line.savings, value: pic.savingsBucket, period: period),
        if (pic.withPeople != 0) _Legend(line: Line.people, value: pic.withPeople, period: period),
        if (pic.deposits > 0) _Legend(line: Line.deposits, value: pic.deposits, period: period),
      ],
    );

    return Panel(
      padding: const EdgeInsets.all(18),
      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [p.surface2, p.surface]),
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, box) {
              final size = (box.maxWidth * .42).clamp(108.0, 146.0);
              return Row(
                children: [
                  ring(size),
                  SizedBox(width: box.maxWidth < 320 ? 12 : 18),
                  Expanded(child: numbers),
                ],
              );
            },
          ),
          if (pic.daysLeft > 0) ...[const SizedBox(height: 16), _TodayStrip(pic: pic)],
        ],
      ),
    );
  }
}

/// "Safe to spend today" with a bar of how much of it is used.
class _TodayStrip extends StatelessWidget {
  const _TodayStrip({required this.pic});
  final MonthPicture pic;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final allow = pic.todayAllowance;
    final left = pic.todayLeft;
    final ratio = allow <= 0 ? 1.0 : (pic.spentToday / allow).clamp(0.0, 1.0);
    final color = left < 0 ? p.coral : (ratio > .8 ? p.amber : p.mint);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: p.bg.withValues(alpha: .45), borderRadius: BorderRadius.circular(18)),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.today_rounded, size: 18, color: color),
              const SizedBox(width: 8),
              Expanded(child: Text('Safe to spend today', style: ts(13.5, 700, p.text))),
              CountUpMoney(left < 0 ? 0 : (left ~/ 100) * 100, ms: 500, style: ts(17, 800, color, tabular: true)),
            ],
          ),
          const SizedBox(height: 8),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: ratio),
            duration: context.motion(700),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(value: v, minHeight: 5, backgroundColor: p.surface2, color: color),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  pic.spentToday == 0
                      ? 'Nothing spent yet today'
                      : (left < 0
                            ? 'Over today\'s amount by ${rupees(-left)}'
                            : '${rupees(pic.spentToday)} spent of ${rupees(allow ~/ 100 * 100)}'),
                  style: ts(12, 600, left < 0 ? p.coral : p.textDim),
                ),
              ),
              Text('${pic.daysLeft} days left', style: ts(12, 600, p.textFaint)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.line, required this.value, required this.period});
  final Line line;
  final int value;
  final Period period;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (label, _, color) = lineStyle(context, line, value);
    return Pressable(
      scale: .98,
      onTap: () => showMonthBreakdown(context, period, open: line),
      child: Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12.5, 600, p.textDim)),
            ),
            FittedBox(child: Text(rupees(value.abs()), style: ts(12.5, 750, p.text, tabular: true))),
            Icon(Icons.chevron_right_rounded, size: 14, color: p.textFaint),
          ],
        ),
      ),
    );
  }
}

class _QuickAdd extends StatelessWidget {
  const _QuickAdd({required this.shortcuts});
  final List<Shortcut> shortcuts;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = AppScope.read(context);
    // Soft fade at the right edge hints that the row scrolls.
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => const LinearGradient(
        colors: [Colors.white, Colors.white, Colors.transparent],
        stops: [0, .88, 1],
      ).createShader(r),
      child: SizedBox(
        height: 44,
        child: ListView.separated(
          padding: const EdgeInsets.only(right: 24),
          scrollDirection: Axis.horizontal,
          itemCount: shortcuts.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, k) {
            final sc = shortcuts[k];
            final c = categoryNamed(sc.category);
            return Pressable(
              onTap: () async {
                final e = await s.quickAdd(sc);
                if (context.mounted) {
                  toast(
                    context,
                    'Added ${sc.title} ${rupees(sc.paise)}',
                    action: 'Undo',
                    onAction: () => s.setVoid(e, true),
                  );
                }
              },
              onLongPress: () async {
                final ok = await confirm(
                  context,
                  'Remove shortcut?',
                  '"${sc.title}" will no longer show here.',
                  yes: 'Remove',
                );
                if (ok) await s.removeShortcut(sc);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: p.line),
                ),
                child: Row(
                  children: [
                    Icon(c.icon, size: 16, color: c.color),
                    const SizedBox(width: 7),
                    Text(sc.title, style: ts(13, 700, p.text)),
                    const SizedBox(width: 6),
                    Text(rupees(sc.paise), style: ts(13, 600, p.textDim, tabular: true)),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _NextUpCard extends StatelessWidget {
  const _NextUpCard({required this.next});
  final NextUp next;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final plan = next.plan;
    final color = plan == null ? p.violet : Color(plan.color);
    final days = dayOf(next.when).difference(dayOf(s.now())).inDays;
    final whenText = plan == null
        ? DateFormat('EEE d MMM · h:mm a').format(next.when)
        : !plan.renews
        ? (days <= 0 ? "Ends today · won't renew" : "Ends in $days ${days == 1 ? 'day' : 'days'} · won't renew")
        : (days < 0
              ? 'Overdue by ${-days} ${-days == 1 ? 'day' : 'days'}'
              : days == 0
              ? 'Due today'
              : 'Due in $days ${days == 1 ? 'day' : 'days'} · ${DateFormat('EEE d MMM').format(next.when)}');
    return Pressable(
      onTap: () => plan != null ? showPlanItem(context, plan) : showEntryDetail(context, next.entry!),
      child: Panel(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            IconBubble(icon: plan == null ? Icons.notifications_active_rounded : planIcon(plan.icon), color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Next up', style: ts(12, 700, color, spacing: .4)),
                  const SizedBox(height: 2),
                  Text(next.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, 700, p.text)),
                  Text(whenText, style: ts(12.5, 600, days < 0 && plan != null ? p.coral : p.textDim)),
                ],
              ),
            ),
            Text(rupees(next.paise), style: ts(15, 750, p.text, tabular: true)),
          ],
        ),
      ),
    );
  }
}

class _PeopleLine extends StatelessWidget {
  const _PeopleLine({required this.get, required this.owe, this.onTap});
  final int get;
  final int owe;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Pressable(
      onTap: onTap,
      child: Panel(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(Icons.people_alt_rounded, size: 20, color: p.sky),
            const SizedBox(width: 10),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: ts(13.5, 650, p.textDim),
                  children: [
                    if (get > 0) ...[
                      const TextSpan(text: 'Owed to you '),
                      TextSpan(text: rupees(get), style: ts(13.5, 800, p.mint)),
                    ],
                    if (get > 0 && owe > 0) const TextSpan(text: '  ·  '),
                    if (owe > 0) ...[
                      const TextSpan(text: 'You owe '),
                      TextSpan(text: rupees(owe), style: ts(13.5, 800, p.coral)),
                    ],
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: p.textFaint),
          ],
        ),
      ),
    );
  }
}

class _NextUpEmpty extends StatelessWidget {
  const _NextUpEmpty();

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
                Text('Add bills in Plan, or a reminder on any entry', style: ts(12.5, 500, p.textDim)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CloseCard extends StatelessWidget {
  const _CloseCard({required this.period});
  final Period period;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Pressable(
      onTap: () => showClosePeriod(context, period),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [p.violet.withValues(alpha: .22), p.sky.withValues(alpha: .12)]),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: p.violet.withValues(alpha: .4)),
        ),
        child: Row(
          children: [
            Icon(Icons.auto_awesome_rounded, color: p.violet),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${period.label} is over', style: ts(14.5, 750, p.text)),
                  Text('See your recap and start fresh', style: ts(12.5, 600, p.textDim)),
                ],
              ),
            ),
            TextButton(
              onPressed: () => AppScope.read(context).closeLater(period),
              child: Text('Not now', style: ts(13, 700, p.textDim)),
            ),
          ],
        ),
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
          Text('Where it went · bills included', style: ts(15, 700, p.text)),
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
