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
import '../../state/banks.dart';
import '../../state/splits.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../breakdown/breakdown_view.dart';
import '../entry/entry_detail.dart';
import '../plan/plan_item_sheet.dart';
import '../settings/bank_page.dart';
import '../settings/settings_screen.dart';
import '../widgets/brand.dart';
import '../widgets/common.dart';
import '../widgets/entry_tile.dart';
import '../widgets/fields.dart';
import 'close_period_sheet.dart';
import 'import_banner.dart';
import 'overspend_card.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onSeeAll, this.onOwes});
  final VoidCallback onSeeAll;
  final VoidCallback? onOwes;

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
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${period.label} · ${period.daysLeft(now)} ${period.daysLeft(now) == 1 ? 'day' : 'days'} left',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ts(13, 600, p.textDim),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                name.isEmpty ? _greeting(now) : '${_greeting(now)}, ${name.split(' ').first}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ts(19, 800, p.text),
                              ),
                            ],
                          ),
                        ),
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
                              decoration: BoxDecoration(shape: BoxShape.circle, color: p.surface2),
                              child: name.isEmpty
                                  ? Icon(Icons.person_rounded, color: p.textDim, size: 22)
                                  : Text(name.characters.first.toUpperCase(), style: ts(17, 800, p.accent)),
                            ),
                          ),
                        ),
                      ],
                    ),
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
                if (state.banks.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  FadeSlideIn(
                    index: i++,
                    child: BankSummary(
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BankPage())),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                FadeSlideIn(
                  index: i++,
                  child: _NextAndOwed(next: next, owed: state.owedTotal, youOwe: state.youOweTotal, onOwes: onOwes),
                ),
                if (shortcuts.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  FadeSlideIn(
                    index: i++,
                    child: _QuickAdd(shortcuts: shortcuts),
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
        if (state.entries.isNotEmpty) ...[
          const SliverToBoxAdapter(child: SizedBox(height: 14)),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(
              child: FadeSlideIn(
                index: i + 4,
                child: OverspendCard(pic: pic),
              ),
            ),
          ),
        ],
        if (state.byCategory(period).isNotEmpty) ...[
          const SliverToBoxAdapter(child: SizedBox(height: 10)),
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

/// The one number that matters, big, with a ring of how much of the month is still free.
/// Under it, where the rest went: tap any of them to see what is inside.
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
    final free = pic.left > 0 ? pic.left.toDouble() : 0.0;
    final used = (pic.moneyIn - (pic.left > 0 ? pic.left : 0)).toDouble();

    return Panel(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Tap to set it to what you really have (adds one "Not tracked" entry for the gap).
                    Pressable(
                      scale: .98,
                      onTap: () => showAppSheet<void>(context, _SetLeftSheet(left: pic.left)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(over ? 'Over by' : 'Left to spend', style: ts(13, 650, over ? p.coral : p.textDim)),
                              const SizedBox(width: 6),
                              Icon(Icons.edit_rounded, size: 14, color: p.textFaint),
                            ],
                          ),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: CountUpMoney(
                              pic.left.abs(),
                              ms: 1100,
                              style: ts(40, 800, over ? p.coral : p.text, tabular: true, spacing: -1.2, height: 1.1),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Pressable(
                      scale: .97,
                      onTap: () => showMonthBreakdown(context, period, open: Line.moneyIn),
                      child: Text.rich(
                        TextSpan(
                          style: ts(13, 600, p.textDim),
                          children: [
                            const TextSpan(text: 'of '),
                            TextSpan(text: rupees(pic.moneyIn), style: ts(13, 750, p.mint, tabular: true)),
                            const TextSpan(text: ' money in'),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // Draws in once; after that, adding an entry glides the arc to its new size.
              TweenAnimationBuilder<double>(
                tween: Tween(end: free + used <= 0 ? 0 : free / (free + used)),
                duration: context.motion(700),
                curve: kSpring,
                builder: (_, v, _) => MoneyRing(
                  size: 88,
                  width: 8,
                  track: p.surface2,
                  segments: [RingSegment(v.clamp(0, 1), p.accent), RingSegment(1 - v.clamp(0, 1), Colors.transparent)],
                  child: Text(
                    leftPct == null ? '—' : '${leftPct < 0 ? 0 : leftPct}%',
                    style: ts(16, 800, (leftPct ?? 1) <= 0 ? p.coral : p.text, tabular: true),
                  ),
                ),
              ),
            ],
          ),
          if (pic.daysLeft > 0) ...[const SizedBox(height: 16), _TodayStrip(pic: pic)],
          const SizedBox(height: 14),
          Container(height: 1, color: p.line),
          const SizedBox(height: 10),
          Row(
            children: [
              _Stat(line: Line.spent, label: 'Spent', value: pic.spent, period: period),
              _Stat(line: Line.committed, label: 'Bills', value: pic.committed, period: period),
              if (pic.savingsBucket > 0)
                _Stat(line: Line.savings, label: 'Saved', value: pic.savingsBucket, period: period),
              if (pic.deposits > 0) _Stat(line: Line.deposits, label: 'Deposit', value: pic.deposits, period: period),
            ],
          ),
        ],
      ),
    );
  }
}

/// One of the small numbers under the hero. Tap to open what is inside it.
class _Stat extends StatelessWidget {
  const _Stat({required this.line, required this.label, required this.value, required this.period});
  final Line line;
  final String label;
  final int value;
  final Period period;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Expanded(
      child: Pressable(
        scale: .94,
        onTap: () => showMonthBreakdown(context, period, open: line),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: ts(12, 600, p.textDim)),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(rupees(value.abs()), style: ts(15, 750, p.text, tabular: true)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "What do you really have left?": types the real amount, shows the gap, adds one entry for it.
class _SetLeftSheet extends StatefulWidget {
  const _SetLeftSheet({required this.left});
  final int left;

  @override
  State<_SetLeftSheet> createState() => _SetLeftSheetState();
}

class _SetLeftSheetState extends State<_SetLeftSheet> {
  final _amount = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final p = context.pal;
    final typed = _amount.text.trim().isNotEmpty;
    final gap = typed ? s.leftGap(parsePaise(_amount.text)) : 0;
    return SheetScaffold(
      title: 'What do you really have left?',
      action: PrimaryButton(
        label: 'Confirm',
        onTap: !typed || gap == 0
            ? null
            : () async {
                await s.setLeftTo(parsePaise(_amount.text));
                if (context.mounted) Navigator.pop(context);
              },
      ),
      children: [
        Text.rich(
          TextSpan(
            style: ts(14, 550, p.textDim),
            children: [
              const TextSpan(text: 'The app counts '),
              TextSpan(text: rupees(widget.left), style: ts(14, 750, p.text, tabular: true)),
              const TextSpan(text: ' left this month.'),
            ],
          ),
        ),
        const FieldLabel('You really have'),
        MoneyField(controller: _amount, big: true, onChanged: (_) => setState(() {})),
        const SizedBox(height: 12),
        Text(
          !typed
              ? 'Type what is really left of this month\'s money.'
              : gap == 0
              ? 'Same as the app. Nothing to change.'
              : gap > 0
              ? '${rupees(gap)} spent that wasn\'t tracked will be added today.'
              : '${rupees(-gap)} money in that wasn\'t tracked will be added today.',
          style: ts(13.5, 650, typed && gap != 0 ? p.text : p.textDim),
        ),
        const SizedBox(height: 6),
        Text(
          'It shows in Activity as "$notTrackedCategory"; void it there to undo. '
          'Bank balances are set apart, in Settings > Bank accounts.',
          style: ts(12, 500, p.textFaint),
        ),
      ],
    );
  }
}

/// Today inside the main card: what is safe to spend today and a bar of how much of it is used.
class _TodayStrip extends StatelessWidget {
  const _TodayStrip({required this.pic});
  final MonthPicture pic;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final allow = pic.todayAllowance;
    final left = pic.todayLeft;
    final ratio = allow <= 0 ? 1.0 : (pic.spentToday / allow).clamp(0.0, 1.0);
    final color = left < 0 ? p.coral : (ratio > .8 ? p.amber : p.accent);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: Text('Safe to spend today', style: ts(13.5, 650, p.text))),
              CountUpMoney(left < 0 ? 0 : (left ~/ 100) * 100, ms: 800, style: ts(19, 800, color, tabular: true)),
            ],
          ),
          const SizedBox(height: 10),
          SoftBar(value: ratio, color: color),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  pic.spentToday == 0
                      ? 'Nothing spent yet today'
                      : (left < 0
                            ? 'Over today\'s amount by ${rupees(-left)}'
                            : '${rupees(pic.spentToday)} of ${rupees(allow ~/ 100 * 100)} used'),
                  style: ts(12, 600, left < 0 ? p.coral : p.textDim),
                ),
              ),
              Text('${pic.daysLeft} ${pic.daysLeft == 1 ? 'day' : 'days'} left', style: ts(12, 600, p.textFaint)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Next bill and money owed to you, side by side as two small tiles (or one wide one).
class _NextAndOwed extends StatelessWidget {
  const _NextAndOwed({required this.next, required this.owed, required this.youOwe, this.onOwes});
  final NextUp? next;
  final int owed;
  final int youOwe;
  final VoidCallback? onOwes;

  @override
  Widget build(BuildContext context) {
    final people = owed > 0 || youOwe > 0;
    final nextTile = next == null ? const _NextUpEmpty() : _NextUpCard(next: next!, compact: people);
    if (!people) return nextTile;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: nextTile),
          const SizedBox(width: 10),
          Expanded(
            child: _OwedTile(owed: owed, youOwe: youOwe, onTap: onOwes),
          ),
        ],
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
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(22)),
                child: Row(
                  children: [
                    Icon(c.icon, size: 16, color: p.soft(c.color)),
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
  const _NextUpCard({required this.next, this.compact = false});
  final NextUp next;

  /// Half-width tile next to "Owed to you": stacked, shorter words.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final plan = next.plan;
    final days = dayOf(next.when).difference(dayOf(s.now())).inDays;
    final overdue = days < 0 && plan != null;
    final whenShort = plan == null
        ? DateFormat('EEE d MMM').format(next.when)
        : !plan.renews
        ? (days <= 0 ? 'Ends today' : 'Ends in $days ${days == 1 ? 'day' : 'days'}')
        : (days < 0
              ? 'Overdue ${-days} ${-days == 1 ? 'day' : 'days'}'
              : days == 0
              ? 'Due today'
              : 'In $days ${days == 1 ? 'day' : 'days'}');
    final whenLong = plan == null
        ? DateFormat('EEE d MMM · h:mm a').format(next.when)
        : !plan.renews
        ? "$whenShort · won't renew"
        : (days > 0 ? '$whenShort · ${DateFormat('EEE d MMM').format(next.when)}' : whenShort);
    final tagColor = overdue ? p.coral : p.amber;
    void open() => plan != null ? showPlanItem(context, plan) : showEntryDetail(context, next.entry!);

    if (compact) {
      return Pressable(
        onTap: open,
        child: Panel(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(whenShort, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, 750, tagColor)),
              const SizedBox(height: 4),
              Text(next.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, 700, p.text)),
              const SizedBox(height: 2),
              Text(rupees(next.paise), style: ts(14, 600, p.textDim, tabular: true)),
            ],
          ),
        ),
      );
    }
    return Pressable(
      onTap: open,
      child: Panel(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            IconBubble(
              icon: plan == null ? Icons.notifications_active_rounded : planIcon(plan.icon),
              color: plan == null ? p.violet : Color(plan.color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Next up', style: ts(12, 700, tagColor, spacing: .3)),
                  const SizedBox(height: 2),
                  Text(next.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, 700, p.text)),
                  Text(whenLong, style: ts(12.5, 600, overdue ? p.coral : p.textDim)),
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

class _OwedTile extends StatelessWidget {
  const _OwedTile({required this.owed, required this.youOwe, this.onTap});
  final int owed;
  final int youOwe;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Pressable(
      onTap: onTap,
      child: Panel(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              owed > 0 ? 'Owed to you' : 'You owe',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ts(12, 750, owed > 0 ? p.mint : p.amber),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(rupees(owed > 0 ? owed : youOwe), style: ts(15, 700, p.text, tabular: true)),
            ),
            const SizedBox(height: 2),
            Text(
              owed > 0 && youOwe > 0 ? 'You owe ${rupees(youOwe)}' : 'See who ›',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ts(14, 600, p.textDim),
            ),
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
        decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(22)),
        child: Row(
          children: [
            Icon(Icons.auto_awesome_rounded, color: p.accent),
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
                Icon(categoryNamed(r.key).icon, size: 16, color: p.soft(categoryNamed(r.key).color)),
                const SizedBox(width: 8),
                Expanded(child: Text(r.key, style: ts(13, 650, p.text))),
                Text(rupees(r.value), style: ts(13, 700, p.text, tabular: true)),
              ],
            ),
            const SizedBox(height: 6),
            SoftBar(value: r.value / max, color: p.soft(categoryNamed(r.key).color)),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}
