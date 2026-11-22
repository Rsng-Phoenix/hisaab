// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/categories.dart';
import '../data/models.dart';
import '../data/money.dart';
import '../data/people_models.dart';
import '../data/plan_models.dart';
import '../data/upi.dart';
import '../data/store.dart';
import '../logic/overspend.dart';
import '../logic/breakdown.dart';
import '../logic/people_math.dart';
import '../logic/period.dart';

import '../logic/plan_math.dart';
import '../logic/reminder_prefs.dart';
import '../services/reminders.dart';
import '../theme/look.dart';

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
  List<Person> people = const [];
  List<Group> groups = const [];
  List<Deal> deals = const [];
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
    people = await store.people();
    groups = await store.groups();
    deals = await store.currentDeals();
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
          spent += e.paise;
        case EntryKind.received:
          received += e.paise;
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
      out.add(Part(line: line, title: e.title, paise: e.paise, at: e.at, category: e.category, entryGid: e.gid));
    }
    for (final d in deals) {
      // Old balances brought in at the start never moved money this period.
      if (!p.contains(d.at) || d.category == openingCategory) continue;
      final mine = d.myDelta;
      if (mine != 0) out.add(Part(line: Line.people, title: d.title, paise: mine, at: d.at, category: d.category));
    }
    return out;
  }

  /// Bills & set-asides for a period, one part per plan item.
  List<Part> _commitments(Period p) {
    final t = now();
    return [
      for (final i in plans)
        if (i.isPayment)
          for (final sl in [i.slot(p, t, entries, profile.salaryDay)])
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

  /// Full plan picture for a period: income, bills & set-asides, savings, free to spend, today.
  ///
  /// One pass sorts every entry and deal into its day; the month totals are the sum of those days,
  /// so Home, Activity, Plan and the overspend log all read the same numbers.
  MonthPicture picture(Period p) {
    final t = now();
    // Every month counts the same way: salary + money in, against everything dated in the month.
    // (The starting balance from setup is kept as a note; it is not used here. 22 Nov 2026.)
    final total = p.end.difference(p.start).inDays;
    int dayIndex(DateTime at) => dayOf(at).difference(p.start).inHours ~/ 24;
    List<int> zeros() => List<int>.filled(total, 0);
    final received = zeros(), spent = zeros(), people = zeros(), deps = zeros();
    var saved = 0;
    for (final x in _parts(p)) {
      switch (x.line) {
        case Line.moneyIn:
          received[dayIndex(x.at)] += x.paise;
        case Line.spent:
          spent[dayIndex(x.at)] += x.paise;
        case Line.people:
          people[dayIndex(x.at)] += x.paise;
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
      days: [
        for (var i = 0; i < total; i++)
          DayFlow(received: received[i], spent: spent[i], people: people[i], deposits: deps[i]),
      ],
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
    for (final d in deals) {
      if (!d.voided && d.category != openingCategory) see(d.at);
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
      m[e.category] = (m[e.category] ?? 0) + e.paise;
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
        .fold<int>(0, (a, e) => a + e.paise);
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
    if (item.shared) {
      // Shared bill: you paid the whole thing; the others owe their equal parts (recorded in the group).
      final deal = buildSplit(
        title: item.name,
        total: paise,
        config: SplitConfig(payer: me, people: [me, ...item.splitWith], groupId: item.splitGroup),
        at: when,
        category: item.category,
      )!;
      await addDeal(deal, planLink: item.id, method: method);
      await savePlanItem(
        item.repeats
            ? item.copyWith(nextDue: addMonths(item.nextDue, item.cycleMonths))
            : item.copyWith(archived: true),
      );
      return entryForDeal(deal.gid)!;
    }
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

  Future<Entry> setVoid(Entry e, bool voided) => revise(e.copyWith(voided: voided));

  Future<List<Entry>> history(String gid) => store.history(gid);

  Entry? byGid(String gid) {
    for (final e in entries) {
      if (e.gid == gid) return e;
    }
    return null;
  }

  // ---------------- people ----------------

  List<Person> get activePeople => people.where((x) => !x.archived).toList();
  List<Group> get activeGroups => groups.where((x) => !x.archived).toList();

  Person? personById(String id) {
    for (final x in people) {
      if (x.id == id) return x;
    }
    return null;
  }

  Group? groupById(String id) {
    for (final x in groups) {
      if (x.id == id) return x;
    }
    return null;
  }

  String nameOf(String id) => id == me ? 'You' : (personById(id)?.name ?? 'Someone');

  Future<void> savePerson(Person x) async {
    await store.savePerson(x);
    people = await store.people();
    notifyListeners();
  }

  Future<void> saveGroup(Group g) async {
    await store.saveGroup(g);
    groups = await store.groups();
    // Bills shared with this group re-split for everyone now in it (past payments stay as they were).
    for (final i in plans.where((i) => i.splitGroup == g.id && !i.archived).toList()) {
      await store.savePlan(i.copyWith(splitWith: g.members));
    }
    plans = await store.plans();
    notifyListeners();
  }

  Deal? dealByGid(String gid) {
    for (final d in deals) {
      if (d.gid == gid) return d;
    }
    return null;
  }

  Entry? entryForDeal(String gid) {
    for (final e in entries) {
      if (e.dealId == gid || e.link == 'd:$gid') return e;
    }
    return null;
  }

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

  /// The employer / company you get reimbursed by (made on first use; rename it in People).
  Future<String> companyId() async {
    for (final x in people) {
      if (x.isCompany && !x.archived) return x.id;
    }
    final c = Person(id: newGid(), name: 'Office', color: 0xFF5AB4FF, createdAt: now(), kind: 'company');
    await savePerson(c);
    return c.id;
  }

  /// You paid something the company will pay back: not your spending, "Office owes you" until received.
  Future<Deal> addReimbursable({
    required String title,
    required int paise,
    required String category,
    required DateTime at,
    String note = '',
  }) async {
    final cid = await companyId();
    return addDeal(
      Deal(
        gid: newGid(),
        title: title,
        total: paise,
        payer: me,
        shares: {cid: paise},
        mode: SplitMode.exact,
        at: at,
        note: note,
        category: category,
        createdAt: now(),
      ),
    );
  }

  /// Your balance with a person across everything (positive = they owe you).
  int balanceOf(String personId) => balanceWith(personId, deals);

  /// Everyone you have an open balance with, biggest first.
  List<MapEntry<String, int>> get balances {
    final out = <MapEntry<String, int>>[];
    for (final x in activePeople) {
      final b = balanceOf(x.id);
      if (b != 0) out.add(MapEntry(x.id, b));
    }
    out.sort((a, b) => b.value.abs().compareTo(a.value.abs()));
    return out;
  }

  int get youGet => balances.where((e) => e.value > 0).fold(0, (a, e) => a + e.value);
  int get youOwe => balances.where((e) => e.value < 0).fold(0, (a, e) => a - e.value);

  /// Deals that matter between you and one person (both involved).
  List<Deal> dealsWith(String personId) => deals.where((d) => d.involvesMe && d.involves(personId)).toList();

  List<Deal> dealsInGroup(String groupId) => deals.where((d) => d.groupId == groupId).toList();

  /// Records a deal and, when you have a share of a split, your share as a Spent entry linked to it.
  Future<Deal> addDeal(Deal d, {String? planLink, String? method}) async {
    final saved = await store.addDeal(d);
    deals = await store.currentDeals();
    await _syncDealEntry(saved, planLink: planLink, method: method);
    notifyListeners();
    return saved;
  }

  Future<Deal> reviseDeal(Deal d) async {
    final saved = await store.reviseDeal(d);
    deals = await store.currentDeals();
    await _syncDealEntry(saved);
    notifyListeners();
    return saved;
  }

  Future<Deal> setDealVoid(Deal d, bool voided) => reviseDeal(d.copyWith(voided: voided));

  Future<List<Deal>> dealHistory(String gid) => store.dealHistory(gid);

  /// Keeps "your share" in the ledger in step with the deal (spending counts only your part).
  Future<void> _syncDealEntry(Deal d, {String? planLink, String? method}) async {
    // Opening balances / PhonePe matching lines are balances only, never your spending.
    final mine = d.kind == DealKind.split && d.category != openingCategory ? d.shareOf(me) : 0;
    final existing = entryForDeal(d.gid);
    if (existing == null) {
      if (mine <= 0 || d.voided) return;
      await add(
        Entry(
          gid: newGid(),
          kind: EntryKind.spent,
          paise: mine,
          title: d.title,
          category: d.category,
          method: d.payer == me ? (method ?? usualMethod) : 'Paid by ${nameOf(d.payer)}',
          at: d.at,
          note: d.note,
          createdAt: now(),
          link: planLink ?? 'd:${d.gid}',
          dealId: d.gid,
        ),
      );
      return;
    }
    final next = existing.copyWith(
      paise: mine > 0 ? mine : existing.paise,
      title: d.title,
      category: d.category,
      at: d.at,
      note: d.note,
      voided: d.voided || mine <= 0,
    );
    if (Entry.diff(existing, next, rupees).isNotEmpty) await revise(next);
  }

  /// PhonePe-style "pay first, split after": turns an already-logged spend into a split.
  /// Your share becomes the spend; the old line is voided (kept, crossed out) so nothing is counted twice.
  Future<Deal?> splitExisting(Entry e, SplitConfig config) async {
    final deal = buildSplit(
      title: e.title,
      total: e.paise,
      config: config,
      at: e.at,
      category: e.category,
      note: e.note,
    );
    if (deal == null) return null;
    final saved = await addDeal(deal, method: e.method);
    await revise(e.copyWith(voided: true, note: e.note.isEmpty ? 'Split later' : '${e.note} · split later'));
    return saved;
  }

  /// Builds a split deal from the split editor's setup. Returns null if the numbers don't add up.
  Deal? buildSplit({
    required String title,
    required int total,
    required SplitConfig config,
    required DateTime at,
    String category = 'Other',
    String note = '',
    String? gid,
  }) {
    final shares = computeShares(total, config);
    if (shares == null) return null;
    return Deal(
      gid: gid ?? newGid(),
      title: title,
      total: total,
      payer: config.payer,
      shares: shares,
      mode: config.mode,
      groupId: config.groupId,
      at: at,
      note: note,
      category: category,
      createdAt: now(),
    );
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
