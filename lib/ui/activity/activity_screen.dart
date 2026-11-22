// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/models.dart';
import '../../data/money.dart';
import '../../data/people_models.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../breakdown/breakdown_view.dart';
import '../entry/entry_detail.dart';
import '../people/deal_detail.dart';
import '../widgets/brand.dart';
import '../widgets/common.dart';
import '../widgets/entry_tile.dart';

enum _Filter { all, spent, received, moved, people, starred }

/// The ledger: one period at a time, grouped by day, with search and filters.
class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  int _offset = 0; // 0 = current period, -1 = previous ...
  _Filter _filter = _Filter.all;
  bool _showVoid = false;
  bool _searching = false;
  final _search = TextEditingController();
  int _dir = 0; // slide direction for period change

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _match(Entry e) {
    if (e.voided && !_showVoid) return false;
    final ok = switch (_filter) {
      _Filter.all => true,
      _Filter.spent => e.kind == EntryKind.spent,
      _Filter.received => e.kind == EntryKind.received,
      _Filter.moved => e.kind == EntryKind.moved,
      _Filter.people => e.dealId != null || (e.link != null && e.link!.startsWith('d:')),
      _Filter.starred => e.important,
    };
    if (!ok) return false;
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return true;
    return e.title.toLowerCase().contains(q) ||
        e.category.toLowerCase().contains(q) ||
        e.note.toLowerCase().contains(q) ||
        e.method.toLowerCase().contains(q) ||
        rupees(e.paise).contains(q);
  }

  /// Money with people that has no ledger entry of its own (loans, settle-ups, bills paid fully for others).
  bool _matchDeal(Deal d) {
    if (d.voided && !_showVoid) return false;
    if (!(_filter == _Filter.all || _filter == _Filter.people)) return false;
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return true;
    return d.title.toLowerCase().contains(q) || rupees(d.total).contains(q);
  }

  void _shift(int by) {
    setState(() {
      _dir = by;
      _offset += by;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = context.pal;
    final period = state.currentPeriod.shift(_offset, state.profile.salaryDay);
    final searchingAll = _search.text.trim().isNotEmpty;
    // A search looks through the whole ledger, not just one period.
    final list = (searchingAll ? state.entries : state.entriesIn(period)).where(_match).toList();
    final pic = state.picture(period);

    final dealRows = state.deals
        .where((d) => d.involvesMe && state.entryForDeal(d.gid) == null)
        .where((d) => searchingAll || period.contains(d.at))
        .where(_matchDeal);
    final rows = <Object>[...list, ...dealRows]..sort((a, b) => _at(b).compareTo(_at(a)));
    final groups = <DateTime, List<Object>>{};
    for (final e in rows) {
      final t = _at(e);
      groups.putIfAbsent(DateTime(t.year, t.month, t.day), () => []).add(e);
    }
    final days = groups.keys.toList();

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 4),
            child: Row(
              children: [
                Expanded(child: Text('Activity', style: ts(26, 800, p.text))),
                Pressable(
                  onTap: () => setState(() {
                    _searching = !_searching;
                    if (!_searching) _search.clear();
                  }),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Icon(_searching ? Icons.close_rounded : Icons.search_rounded, color: p.text),
                  ),
                ),
              ],
            ),
          ),
          AnimatedSize(
            duration: context.motion(240),
            curve: Curves.easeOutCubic,
            child: _searching
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                    child: TextField(
                      controller: _search,
                      autofocus: true,
                      onChanged: (_) => setState(() {}),
                      style: ts(15, 600, p.text),
                      decoration: InputDecoration(
                        hintText: 'Search name, category, note, amount',
                        prefixIcon: Icon(Icons.search_rounded, color: p.textFaint),
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          if (!searchingAll)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => _shift(-1),
                    icon: Icon(Icons.chevron_left_rounded, color: p.text),
                    tooltip: 'Previous month',
                  ),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: context.motion(260),
                      transitionBuilder: (child, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween(begin: Offset(.15 * _dir, 0), end: Offset.zero).animate(a),
                          child: child,
                        ),
                      ),
                      child: Column(
                        key: ValueKey(period.start),
                        children: [
                          Text(period.label, style: ts(15, 750, p.text)),
                          // Same sum as Home and Plan > Budget: money in, everything out, what's left.
                          // Tap to see what is inside each number.
                          Pressable(
                            onTap: () => showMonthBreakdown(context, period),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    'In ${rupees(pic.moneyIn)} · Out ${rupees(pic.moneyIn - pic.left)} · '
                                    '${pic.left < 0 ? 'Over by ${rupees(-pic.left)}' : 'Left ${rupees(pic.left)}'}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: ts(12, 600, pic.left < 0 ? p.coral : p.textDim),
                                  ),
                                ),
                                Icon(Icons.expand_more_rounded, size: 16, color: p.textFaint),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _offset >= 0 ? null : () => _shift(1),
                    icon: Icon(Icons.chevron_right_rounded, color: _offset >= 0 ? p.textFaint : p.text),
                    tooltip: 'Next month',
                  ),
                ],
              ),
            ),
          SizedBox(
            height: 50,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              children: [
                for (final f in _Filter.values) ...[
                  PillChip(
                    dense: true,
                    label: switch (f) {
                      _Filter.all => 'All',
                      _Filter.spent => 'Spent',
                      _Filter.received => 'Received',
                      _Filter.moved => 'Saved',
                      _Filter.people => 'People',
                      _Filter.starred => 'Starred',
                    },
                    icon: f == _Filter.starred ? Icons.star_rounded : null,
                    color: f == _Filter.starred ? p.amber : null,
                    selected: _filter == f,
                    onTap: () => setState(() => _filter = f),
                  ),
                  const SizedBox(width: 8),
                ],
                PillChip(
                  dense: true,
                  label: 'Voided',
                  icon: _showVoid ? Icons.visibility_rounded : Icons.visibility_off_outlined,
                  color: p.textDim,
                  selected: _showVoid,
                  onTap: () => setState(() => _showVoid = !_showVoid),
                ),
              ],
            ),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: context.motion(260),
              child: list.isEmpty
                  ? ListView(
                      key: ValueKey('empty${period.start}$_filter'),
                      children: [
                        const SizedBox(height: 40),
                        EmptyState(
                          icon: const HisaabLogo(size: 56),
                          title: searchingAll ? 'No matches' : 'Nothing here yet',
                          body: searchingAll
                              ? 'Try another word or amount.'
                              : 'Entries for ${period.label} will show up here.',
                        ),
                      ],
                    )
                  : ListView.builder(
                      key: ValueKey('list${period.start}$_filter$_showVoid$searchingAll'),
                      padding: const EdgeInsets.fromLTRB(4, 4, 4, 120),
                      itemCount: days.length,
                      itemBuilder: (_, i) {
                        final day = days[i];
                        final items = groups[day]!;
                        final out = items.whereType<Entry>().fold<int>(0, (a, e) => a + (e.voided ? 0 : -e.signed));
                        return FadeSlideIn(
                          index: i,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
                                child: Row(
                                  children: [
                                    Expanded(child: Text(_dayLabel(day, state.now()), style: ts(13, 750, p.textDim))),
                                    Text(
                                      out >= 0 ? '−${rupees(out)}' : '+${rupees(-out)}',
                                      style: ts(12.5, 700, p.textFaint, tabular: true),
                                    ),
                                  ],
                                ),
                              ),
                              for (final e in items)
                                if (e is Entry)
                                  EntryTile(
                                    key: ValueKey(e.gid),
                                    entry: e,
                                    showDate: searchingAll,
                                    highlight: e.gid == state.lastSavedGid,
                                    onTap: () => showEntryDetail(context, e),
                                  )
                                else if (e is Deal)
                                  DealTile(key: ValueKey('d${e.gid}'), deal: e),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

DateTime _at(Object o) => o is Entry ? o.at : (o as Deal).at;

String _dayLabel(DateTime d, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(d).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return DateFormat(d.year == now.year ? 'EEEE, d MMM' : 'EEE, d MMM y').format(d);
}
