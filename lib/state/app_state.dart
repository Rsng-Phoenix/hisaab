// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/categories.dart';
import '../data/models.dart';
import '../data/money.dart';
import '../data/plan_models.dart';
import '../data/upi.dart';
import '../data/store.dart';
import '../logic/overspend.dart';
import '../logic/breakdown.dart';
import '../logic/period.dart';

import '../logic/plan_math.dart';
import '../logic/reminder_prefs.dart';
import '../services/reminders.dart';
import '../theme/look.dart';
import 'splits.dart';

class PeriodTotals {
  const PeriodTotals({required this.income, required this.received, required this.spent, required this.moved});
  final int income; // planned monthly money
  final int received; // extra money logged as Received in the period
  final int spent;
  final int moved; // moved to savings / investments
  int get available => income + received;
  int get left => available - spent - moved;
}

/// The single most relevant upcoming thing for the Home card.
class NextUp {
  const NextUp({required this.title, required this.when, required this.paise, this.entry, this.plan});
  final String title;
  final DateTime when;
  final int paise;
  final Entry? entry;
  final PlanItem? plan;
}

class BudgetStatus {
  const BudgetStatus(this.category, this.spent, this.limit);
  final String category;
  final int spent;
  final int limit;
  double get ratio => limit <= 0 ? 0 : spent / limit;
}

class AppState extends ChangeNotifier {
  AppState(this.store, {DateTime Function()? clock, Reminders? reminders})
    : _clock = clock ?? DateTime.now,
      reminders = reminders ?? NoReminders();

  final LedgerStore store;
  final Reminders reminders;
  final DateTime Function() _clock;
  DateTime now() => _clock();

  Profile profile = const Profile();
  MoneyPlan plan = const MoneyPlan();
  List<Entry> entries = const [];
  List<PlanItem> plans = const [];
  List<PeriodClose> closes = const [];
  bool ready = false;

  /// Bumped whenever an entry is saved, so widgets can play a "just changed" animation.
  int lastSavedTick = 0;

  /// Good moments worth a small celebration (goal reached, month within budget). The shell shows them.
  final celebration = ValueNotifier<String?>(null);
  String? lastSavedGid;

  Future<void> load() async {
    final kv = await store.readKv();
    _settings = Map.of(kv);
    profile = Profile.fromKv(kv);
    plan = MoneyPlan.fromKv(kv);
    entries = await store.currentEntries();
    plans = await store.plans();
    closes = await store.closes();
    await migrateOwes(); // once: the old Owes me list moves into the split book
    ready = true;
    notifyListeners();
    _scheduleReminders();
  }

  // ---------------- small settings (backup times, security, UPI IDs) ----------------

  Map<String, String> _settings = {};
  String? setting(String key) => _settings[key];

  Future<void> setSetting(String key, String value) async {
    _settings[key] = value;
    await store.writeKv({key: value});
    notifyListeners();
  }

  /// Settings > Appearance: accent, background and effects.
  Look get look => Look.decode(setting('look'));
  Future<void> saveLook(Look l) => setSetting('look', l.encode());

  bool get lockOn => setting('sec.lock') == '1';
  int get lockAfterSeconds => int.tryParse(setting('sec.lockAfter') ?? '') ?? 60;
  bool get hideInRecents => setting('sec.hide') == '1';

  DateTime? _time(String key) {
    final v = int.tryParse(setting(key) ?? '');
    return v == null ? null : DateTime.fromMillisecondsSinceEpoch(v);
  }

  DateTime? get lastAutoBackup => _time('backup.auto');
  DateTime? get lastSavedBackup => _time('backup.saved');

  List<UpiId> get upiIds {
    try {
      return (jsonDecode(setting('upi.ids') ?? '[]') as List<dynamic>)
          .map((e) => UpiId.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveUpiIds(List<UpiId> ids) => setSetting('upi.ids', jsonEncode(ids.map((e) => e.toJson()).toList()));

  ThemeMode get themeMode => switch (profile.themeMode) {
    'dark' => ThemeMode.dark,
    'light' => ThemeMode.light,
    _ => ThemeMode.system,
  };

  Future<void> saveProfile(Profile p) async {
    profile = p;
    await store.writeKv(p.toKv());
    notifyListeners();
  }

  Future<void> saveMoneyPlan(MoneyPlan p) async {
    plan = p;
    await store.writeKv(p.toKv());
    notifyListeners();
  }

  // ---------------- periods & totals ----------------

  Period get currentPeriod => Period.containing(now(), profile.salaryDay);

  List<Entry> entriesIn(Period p) => entries.where((e) => p.contains(e.at)).toList();

  PeriodTotals totals(Period p) {
    var received = 0, spent = 0, moved = 0;
    for (final e in entries) {
      if (e.voided || !p.contains(e.at)) continue;
      switch (e.kind) {
        case EntryKind.spent:
          spent += e.mine;
        case EntryKind.received:
          received += e.mine;
        case EntryKind.moved:
          moved += e.paise;
      }
    }
    return PeriodTotals(income: profile.monthlyPaise, received: received, spent: spent, moved: moved);
  }

  bool _isPlanPayment(Entry e) => e.link != null && e.kind == EntryKind.spent && planById(e.link!) != null;

  /// Every amount that counts in a period, one [Part] each. [picture] adds these up and [breakdown]
  /// lists them, so the totals on Home, Activity and Plan always match their dropdowns.
  List<Part> _parts(Period p) {
    final out = <Part>[];
    for (final e in entries) {
      if (e.voided || !p.contains(e.at)) continue;
      // Paid for someone else / their money coming in: only your own part counts.
      final paise = e.kind == EntryKind.moved ? e.paise : e.mine;
      if (paise <= 0) continue;
      final Line line;
      if (e.category == depositCategory && e.kind != EntryKind.received) {
        line = Line.deposits; // comes back later: not spending, not savings
      } else {
        switch (e.kind) {
          case EntryKind.received:
            line = Line.moneyIn;
          case EntryKind.moved:
            line = Line.savings;
          case EntryKind.spent:
            if (_isPlanPayment(e)) continue; // already counted in "bills & set-asides"
            line = Line.spent;
        }
      }
      out.add(Part(line: line, title: e.title, paise: paise, at: e.at, category: e.category, entryGid: e.gid));
    }
    return out;
  }

  /// Bills & set-asides for a period, one part per plan item.
  List<Part> _commitments(Period p) {
    return [
      for (final i in plans)
        if (i.isPayment)
          for (final sl in [slotOf(i, p)])
            // Removed / finished items only count where a payment for them was actually logged.
            if (!i.archived || sl.paidHere > 0)
              Part(
                line: Line.committed,
                title: i.name,
                paise: sl.reserve,
                at: i.nextDue,
                category: i.category,
                due: sl.state,
                paidHere: sl.paidHere,
                nextDue: i.nextDue,
              ),
    ];
  }

  // ---------------- set aside: what you really put aside each month ----------------

  static const _asidesKey = 'asides';
  static const asideRemindDays = 3;

  /// Ticks per bill: {bill id: {month index of the period: paise}}.
  Map<String, Asides> get _asides {
    try {
      final raw = jsonDecode(setting(_asidesKey) ?? '{}') as Map<String, dynamic>;
      return {
        for (final e in raw.entries)
          e.key: {
            for (final x in (e.value as Map<String, dynamic>).entries) int.parse(x.key): (x.value as num).toInt(),
          },
      };
    } catch (_) {
      return const {};
    }
  }

  Asides asidesOf(String id) => _asides[id] ?? const {};

  /// Settings switch: a missed set-aside goes to the month the bill is due (on), or is spread over
  /// the months left (off, the default).
  bool get missedToDue => setting('aside.toDue') == '1';
  Future<void> setMissedToDue(bool on) => setSetting('aside.toDue', on ? '1' : '0');

  /// What [i] means for period [p] (bills you save up for use what you really set aside).
  PlanSlot slotOf(PlanItem i, Period p) =>
      i.slot(p, now(), entries, profile.salaryDay, asides: asidesOf(i.id), missedToDue: missedToDue);

  /// Really set aside so far towards [i]'s next payment.
  int readyOf(PlanItem i) => i.readyBy(now(), profile.salaryDay, linked: entries, asides: asidesOf(i.id));

  /// What [i] should set aside this month (missed months already spread in).
  int shareNowOf(PlanItem i) =>
      i.shareNow(now(), profile.salaryDay, linked: entries, asides: asidesOf(i.id), missedToDue: missedToDue);

  /// Missed in earlier months for [i] (now spread over the months left).
  int missedOf(PlanItem i) => i.missedBefore(now(), profile.salaryDay, linked: entries, asides: asidesOf(i.id));

  /// Really set aside for [i] in [p] (this month by default).
  int asideIn(PlanItem i, [Period? p]) => i.asideIn(p ?? currentPeriod, linked: entries, asides: asidesOf(i.id));

  /// Ticks [i] as [paise] really set aside in [p] (this month by default). 0 clears the tick.
  Future<void> setAside(PlanItem i, int paise, [Period? p]) async {
    final all = {for (final e in _asides.entries) e.key: Map<int, int>.of(e.value)};
    final mine = all.putIfAbsent(i.id, () => <int, int>{});
    final key = monthIndex((p ?? currentPeriod).start);
    if (paise <= 0) {
      mine.remove(key);
    } else {
      mine[key] = paise;
    }
    if (mine.isEmpty) all.remove(i.id);
    await setSetting(
      _asidesKey,
      jsonEncode({
        for (final e in all.entries) e.key: {for (final x in e.value.entries) '${x.key}': x.value},
      }),
    );
    _scheduleReminders();
  }

  /// A "Set aside done" from a bank SMS for [i]: adds to the month's tick when there is one
  /// (without a tick the linked entry itself counts).
  Future<void> addAsideFromEntry(PlanItem i, Entry e) async {
    final p = Period.containing(e.at, profile.salaryDay);
    final tick = asidesOf(i.id)[monthIndex(p.start)];
    if (tick != null) await setAside(i, tick + e.paise, p);
  }

  /// Bills you save up for that still need money set aside this month: (bill, still to set aside).
  List<(PlanItem, int)> get asideStillDue => [
    for (final i in activePayments)
      if (i.usesSpread)
        for (final left in [shareNowOf(i) - asideIn(i)])
          if (left > 0) (i, left),
  ];

  /// Money in the bank already promised to bills: what bills you save up for have put aside so far,
  /// plus bills due this month and not paid yet.
  int get earmarked {
    final p = currentPeriod;
    var sum = 0;
    for (final i in activePayments) {
      if (i.usesSpread) {
        sum += readyOf(i);
      } else {
        final sl = slotOf(i, p);
        sum += (sl.reserve - sl.paidHere).clamp(0, sl.reserve);
      }
    }
    return sum;
  }

  /// Bills & set-asides for a period, split in two: what was already paid from this period's money
  /// (rent paid on the 10th) and what is still being put aside for later bills. Adds up to
  /// [MonthPicture.committed].
  ({int paid, int aside, int asideCount}) commitmentsSplit(Period p) {
    var paid = 0, aside = 0, count = 0;
    for (final x in _commitments(p)) {
      final done = x.paidHere.clamp(0, x.paise);
      paid += done;
      if (x.paise > done) {
        aside += x.paise - done;
        count++;
      }
    }
    return (paid: paid, aside: aside, asideCount: count);
  }

  /// Full plan picture for a period: income, bills & set-asides, savings, free to spend, today.
  ///
  /// One pass sorts every entry into its day; the month totals are the sum of those days,
  /// so Home, Activity, Plan and the overspend log all read the same numbers.
  MonthPicture picture(Period p) {
    final t = now();
    // Every month counts the same way: salary + money in, against everything dated in the month.
    // (The starting balance from setup is kept as a note; it is not used here. 22 Nov 2026.)
    final total = p.end.difference(p.start).inDays;
    int dayIndex(DateTime at) => dayOf(at).difference(p.start).inHours ~/ 24;
    List<int> zeros() => List<int>.filled(total, 0);
    final received = zeros(), spent = zeros(), deps = zeros();
    var saved = 0;
    for (final x in _parts(p)) {
      switch (x.line) {
        case Line.moneyIn:
          received[dayIndex(x.at)] += x.paise;
        case Line.spent:
          spent[dayIndex(x.at)] += x.paise;
        case Line.deposits:
          deps[dayIndex(x.at)] += x.paise;
        case Line.savings:
          saved += x.paise;
        case Line.committed:
          break;
      }
    }
    final committed = _commitments(p).fold(0, (a, x) => a + x.paise);
    final current = p.contains(t);
    return MonthPicture(
      start: p.start,
      days: [for (var i = 0; i < total; i++) DayFlow(received: received[i], spent: spent[i], deposits: deps[i])],
      today: current ? dayIndex(t) : (t.isBefore(p.start) ? -1 : total - 1),
      current: current,
      income: profile.monthlyPaise,
      committed: committed,
      saveTarget: plan.saveTarget,
      saved: saved,
      rollover: plan.rollover,
    );
  }

  /// What is inside each line of [picture] for a period. [saveTarget] lets Plan > Budget show the
  /// saving amount being dragged; by default it is the plan's target, like [picture].
  Breakdown breakdown(Period p, {int? saveTarget}) {
    final parts = _parts(p);
    final saved = parts.where((x) => x.line == Line.savings).fold(0, (a, x) => a + x.paise);
    final target = saveTarget ?? plan.saveTarget;
    return Breakdown([
      if (profile.monthlyPaise > 0)
        Part(line: Line.moneyIn, title: monthlyIncomeLabel, paise: profile.monthlyPaise, at: p.start),
      ...parts,
      ..._commitments(p),
      if (target > saved) Part(line: Line.savings, title: plannedSavingLabel, paise: target - saved, at: p.start),
    ]);
  }

  static const notTrackedSpentTitle = 'Spent, not tracked';
  static const notTrackedInTitle = 'Money in, not tracked';

  /// The gap between this month's "Left to spend" and what you really have left:
  /// above 0 = spending the app missed, below 0 = money in it missed.
  int leftGap(int real) => picture(currentPeriod).left - real;

  /// Makes this month's "Left to spend" equal [real] by adding one entry for the gap, dated now.
  /// It shows in Activity like any entry, so it can be checked or undone (void it).
  Future<Entry?> setLeftTo(int real) async {
    final gap = leftGap(real);
    if (gap == 0) return null;
    return add(
      Entry(
        gid: newGid(),
        kind: gap > 0 ? EntryKind.spent : EntryKind.received,
        paise: gap.abs(),
        title: gap > 0 ? notTrackedSpentTitle : notTrackedInTitle,
        category: notTrackedCategory,
        method: 'Bank',
        at: now(),
        createdAt: now(),
      ),
    );
  }

  static const monthlyIncomeLabel = 'Monthly income';
  static const plannedSavingLabel = 'Planned, not moved yet';

  /// Each month from the first one with real money in it up to this one, newest first.
  /// Uses [picture], so every number matches Home and Activity for that month.
  List<MonthOutcome> monthOutcomes() {
    DateTime? first;
    void see(DateTime at) {
      if (first == null || at.isBefore(first!)) first = at;
    }

    for (final e in entries) {
      if (!e.voided && e.category != openingCategory) see(e.at);
    }
    final from = first;
    if (from == null) return const [];
    final cur = currentPeriod;
    final out = <MonthOutcome>[];
    for (var p = cur; out.length < overspendHistoryMonths; p = p.shift(-1, profile.salaryDay)) {
      out.add(MonthOutcome(label: p.label, start: p.start, left: picture(p).left, current: p == cur));
      if (!p.start.isAfter(from)) break; // reached the first month with money in it
    }
    return out;
  }

  /// Spending per category in a period, biggest first.
  List<MapEntry<String, int>> byCategory(Period p) {
    final m = <String, int>{};
    for (final e in entries) {
      if (e.voided || e.kind != EntryKind.spent || !p.contains(e.at)) continue;
      if (e.mine > 0) m[e.category] = (m[e.category] ?? 0) + e.mine;
    }
    return m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }

  List<BudgetStatus> budgets(Period p) {
    final spent = {for (final c in byCategory(p)) c.key: c.value};
    return plan.budgets.entries.map((b) => BudgetStatus(b.key, spent[b.key] ?? 0, b.value)).toList()
      ..sort((a, b) => b.ratio.compareTo(a.ratio));
  }

  BudgetStatus? budgetFor(String category, Period p) {
    final limit = plan.budgets[category];
    if (limit == null) return null;
    final spent = entries
        .where((e) => !e.voided && e.kind == EntryKind.spent && e.category == category && p.contains(e.at))
        .fold<int>(0, (a, e) => a + e.mine);
    return BudgetStatus(category, spent, limit);
  }

  // ---------------- plan items ----------------

  List<PlanItem> get activePayments => plans.where((i) => !i.archived && i.isPayment).toList();
  List<PlanItem> get activeGoals => plans.where((i) => !i.archived && i.isGoal).toList();
  List<PlanItem> get activeDeposits => plans.where((i) => !i.archived && i.isDeposit).toList();

  PlanItem? planById(String id) {
    for (final i in plans) {
      if (i.id == id) return i;
    }
    return null;
  }

  Future<void> savePlanItem(PlanItem item) async {
    await store.savePlan(item);
    plans = await store.plans();
    notifyListeners();
    _scheduleReminders();
  }

  Future<void> archivePlanItem(PlanItem item, {bool archived = true}) =>
      savePlanItem(item.copyWith(archived: archived));

  /// Logs the payment in the ledger (linked to the item) and moves the due date on.
  Future<Entry> markPaid(PlanItem item, {required int paise, required String method, DateTime? at}) async {
    final when = at ?? now();
    final saved = await add(
      Entry(
        gid: newGid(),
        kind: EntryKind.spent,
        paise: paise,
        title: item.name,
        category: item.category,
        method: method,
        at: when,
        createdAt: now(),
        link: item.id,
      ),
    );
    final next = item.repeats
        ? item.copyWith(nextDue: addMonths(item.nextDue, item.cycleMonths))
        : item.copyWith(archived: true);
    await savePlanItem(next);
    return saved;
  }

  /// Payments due within [days], soonest first (overdue included).
  List<PlanItem> dueSoon({int days = 30}) {
    final limit = dayOf(now()).add(Duration(days: days));
    return activePayments.where((i) => !dayOf(i.nextDue).isAfter(limit)).toList()
      ..sort((a, b) => a.nextDue.compareTo(b.nextDue));
  }

  NextUp? get nextUp {
    final t = now();
    NextUp? best;
    for (final e in entries) {
      final r = e.remindAt;
      if (e.voided || r == null || r.isBefore(t)) continue;
      if (best == null || r.isBefore(best.when)) best = NextUp(title: e.title, when: r, paise: e.paise, entry: e);
    }
    for (final i in dueSoon(days: 45)) {
      final when = i.nextDue;
      if (best == null || when.isBefore(best.when)) best = NextUp(title: i.name, when: when, paise: i.paise, plan: i);
    }
    return best;
  }

  // ---------------- closing periods ----------------

  /// When the user started (set at onboarding; older installs fall back to the first logged entry).
  DateTime get startedOn {
    final since = profile.since;
    if (since != null) return since;
    if (entries.isEmpty) return now();
    return entries.map((e) => e.createdAt).reduce((a, b) => a.isBefore(b) ? a : b);
  }

  bool isClosed(Period p) => closes.any((c) => c.start == p.start);

  /// How many days into a new month the "close last month" card stays on Home.
  static const closeAskDays = 10;

  /// The previous period, if it ended, had activity and hasn't been closed yet.
  Period? get periodToClose {
    final prev = currentPeriod.shift(-1, profile.salaryDay);
    if (isClosed(prev)) return null;
    // Never offer to close a period from before the user started using Hisaab.
    if (prev.start.isBefore(Period.containing(startedOn, profile.salaryDay).start)) return null;
    if (!entries.any((e) => prev.contains(e.at))) return null;
    // Ask only in the first days of the new month, and not again after "Not now".
    if (now().difference(currentPeriod.start).inDays > closeAskDays) return null;
    if (setting('close.later') == '${prev.start.millisecondsSinceEpoch}') return null;
    return prev;
  }

  Future<void> closeLater(Period p) => setSetting('close.later', '${p.start.millisecondsSinceEpoch}');

  /// Closes [p]. action: 'carry' (left over goes into the next period), 'save' (moved to savings), 'none'.
  Future<void> closePeriod(Period p, String action) async {
    if (isClosed(p)) return;
    final pic = picture(p);
    final left = pic.left;
    final label = DateFormat('MMM').format(p.start);
    final next = p.shift(1, profile.salaryDay);
    if (left != 0 && action == 'carry') {
      await add(
        Entry(
          gid: newGid(),
          kind: left > 0 ? EntryKind.received : EntryKind.spent,
          paise: left.abs(),
          title: left > 0 ? 'Carried from $label' : 'Overspent in $label',
          category: 'Carried over',
          method: 'Bank',
          at: next.start,
          createdAt: now(),
        ),
      );
    } else if (left > 0 && action == 'save') {
      await add(
        Entry(
          gid: newGid(),
          kind: EntryKind.moved,
          paise: left,
          title: 'Left over from $label',
          category: 'Savings',
          method: 'Bank',
          at: p.end.subtract(const Duration(minutes: 1)),
          createdAt: now(),
        ),
      );
    }
    await store.addClose(
      PeriodClose(
        start: p.start,
        end: p.end,
        closedAt: now(),
        income: pic.moneyIn,
        spent: pic.spent + pic.committed,
        saved: pic.savingsBucket,
        left: left,
        action: action,
      ),
    );
    closes = await store.closes();
    if (left >= 0) celebration.value = '$label closed within budget';
    notifyListeners();
  }

  // ---------------- entries ----------------

  /// Category the user last picked for a name like this one (learned, case-insensitive).
  String? suggestCategory(String title, EntryKind kind) {
    final key = title.trim().toLowerCase();
    if (key.length < 2) return null;
    for (final e in entries) {
      if (e.kind == kind && e.title.trim().toLowerCase() == key) return e.category;
    }
    for (final e in entries) {
      if (e.kind == kind && e.title.trim().toLowerCase().startsWith(key)) return e.category;
    }
    final known = knownCategory(key);
    if (known != null && kind == EntryKind.spent) return known;
    final hit = categoriesFor(kind).where((c) => c.name.toLowerCase().startsWith(key));
    return hit.isEmpty ? null : hit.first.name;
  }

  /// Most used payment method (default for new entries).
  String get usualMethod {
    final count = <String, int>{};
    for (final e in entries.take(50)) {
      count[e.method] = (count[e.method] ?? 0) + 1;
    }
    if (count.isEmpty) return 'UPI';
    return (count.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
  }

  Future<Entry> add(Entry e) async {
    final goal = e.kind == EntryKind.moved && e.link != null ? planById(e.link!) : null;
    final before = goal != null && goal.isGoal ? goal.savedFrom(entries) : null;
    final saved = await store.add(e);
    entries = await store.currentEntries();
    if (before != null && before < goal!.paise && goal.savedFrom(entries) >= goal.paise) {
      celebration.value = 'Goal reached: ${goal.name}';
    }
    lastSavedGid = saved.gid;
    lastSavedTick++;
    notifyListeners();
    _scheduleReminders();
    return saved;
  }

  Future<Entry> revise(Entry e) async {
    final saved = await store.revise(e);
    entries = await store.currentEntries();
    lastSavedGid = saved.gid;
    lastSavedTick++;
    notifyListeners();
    _scheduleReminders();
    return saved;
  }

  /// Voiding a payment that was split or paid back also takes it out of the split book.
  Future<Entry> setVoid(Entry e, bool voided) async {
    if (voided && e.others > 0) {
      await dropOthersOf(e.gid);
      return revise(e.copyWith(voided: true, others: 0));
    }
    return revise(e.copyWith(voided: voided));
  }

  Future<List<Entry>> history(String gid) => store.history(gid);

  Entry? byGid(String gid) {
    for (final e in entries) {
      if (e.gid == gid) return e;
    }
    return null;
  }

  // ---------------- plan deposits ----------------

  /// Deposit returned (fully or partly): logs it as money received and closes the deposit.
  Future<void> depositBack(PlanItem item, {required int paise, DateTime? at}) async {
    if (paise > 0) {
      await add(
        Entry(
          gid: newGid(),
          kind: EntryKind.received,
          paise: paise,
          title: '${item.name} back',
          category: 'Deposit back',
          method: 'Bank',
          at: at ?? now(),
          createdAt: now(),
          link: item.id,
        ),
      );
    }
    await savePlanItem(item.copyWith(archived: true));
  }

  // ---------------- shortcuts ----------------

  Future<void> addShortcut(Shortcut s) async {
    final list = [...plan.shortcuts.where((x) => x.title.toLowerCase() != s.title.toLowerCase()), s];
    await saveMoneyPlan(plan.copyWith(shortcuts: list.length > 8 ? list.sublist(list.length - 8) : list));
  }

  Future<void> removeShortcut(Shortcut s) =>
      saveMoneyPlan(plan.copyWith(shortcuts: plan.shortcuts.where((x) => x.title != s.title).toList()));

  Future<Entry> quickAdd(Shortcut s) => add(
    Entry(
      gid: newGid(),
      kind: EntryKind.spent,
      paise: s.paise,
      title: s.title,
      category: s.category,
      method: s.method,
      at: now(),
      createdAt: now(),
    ),
  );

  // ---------------- reminders ----------------

  Timer? _remTimer;

  /// Rebuilds the phone's notification schedule (debounced; cheap).
  void _scheduleReminders() {
    _remTimer?.cancel();
    _remTimer = Timer(const Duration(milliseconds: 600), () => reminders.replaceAll(reminderSpecs()));
  }

  /// Settings > Reminders (defaults match the old fixed reminders).
  ReminderPrefs get reminderPrefs => ReminderPrefs.decode(setting('reminders'));

  Future<void> saveReminderPrefs(ReminderPrefs r) async {
    await setSetting('reminders', r.encode());
    _scheduleReminders();
  }

  /// Every notification Hisaab should have booked right now. Each one fires once; the list is
  /// rebuilt (old ones cancelled) whenever data or settings change, so nothing repeats on its own.
  List<ReminderSpec> reminderSpecs() {
    final r = reminderPrefs;
    if (!r.on) return const [];
    final out = <ReminderSpec>[];
    for (final e in entries) {
      if (e.voided || e.remindAt == null) continue;
      out.add(ReminderSpec('e:${e.gid}', e.remindAt!, e.title, '${rupees(e.paise)} · ${e.category}'));
    }
    for (final i in activePayments) {
      final days = i.remindDays ?? r.billDays;
      if (days == ReminderPrefs.billOff) continue;
      final due = dayOf(i.nextDue);
      final when = DateFormat('EEE d MMM').format(due);
      if (!i.renews) {
        final before = i.remindDays ?? r.endDays;
        out.add(
          ReminderSpec(
            'end:${i.id}:${due.millisecondsSinceEpoch}',
            atMinutes(due.subtract(Duration(days: before)), r.minutes),
            '${i.name} ends in $before ${before == 1 ? 'day' : 'days'}',
            "It won't renew. Renew it or let it end.",
          ),
        );
        continue;
      }
      out.add(
        ReminderSpec(
          'p$days:${i.id}:${due.millisecondsSinceEpoch}',
          atMinutes(due.subtract(Duration(days: days)), r.minutes),
          '${i.name} due in $days ${days == 1 ? 'day' : 'days'}',
          '${rupees(i.paise)} on $when',
        ),
      );
      if (r.dueDay) {
        out.add(
          ReminderSpec(
            'p0:${i.id}:${due.millisecondsSinceEpoch}',
            atMinutes(due, r.minutes),
            '${i.name} is due today',
            '${rupees(i.paise)} · open Hisaab to mark it paid',
          ),
        );
      }
    }
    // A few days before salary day: anything not set aside yet counts as missed after it.
    final still = asideStillDue;
    if (still.isNotEmpty) {
      final at = atMinutes(dayOf(currentPeriod.end).subtract(const Duration(days: asideRemindDays)), r.minutes);
      final total = still.fold(0, (a, x) => a + x.$2);
      out.add(
        ReminderSpec(
          'aside:${currentPeriod.start.millisecondsSinceEpoch}',
          at,
          'Set aside ${rupees(total)} before salary day',
          '${still.map((x) => x.$1.name).join(', ')}. Not set aside by then moves to the next months.',
        ),
      );
    }
    if (r.daily) {
      // The next few evenings, one alarm each; today is skipped once something is logged today.
      final today = dayOf(now());
      final loggedToday = entries.any((e) => !e.voided && dayOf(e.createdAt) == today);
      for (var d = 0; d < ReminderPrefs.dailyAhead; d++) {
        final day = today.add(Duration(days: d));
        if (d == 0 && loggedToday) continue;
        out.add(
          ReminderSpec(
            'daily:${day.millisecondsSinceEpoch}',
            atMinutes(day, r.dailyMinutes),
            "Log today's spends",
            'Anything you paid today? It takes a few seconds.',
          ),
        );
      }
    }
    return out;
  }

  @override
  void dispose() {
    _remTimer?.cancel();
    super.dispose();
  }
}

/// Makes [AppState] reachable from any widget: `AppScope.of(context)`.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Read without subscribing to rebuilds (for callbacks).
  static AppState read(BuildContext context) =>
      (context.getElementForInheritedWidgetOfExactType<AppScope>()!.widget as AppScope).notifier!;
}
