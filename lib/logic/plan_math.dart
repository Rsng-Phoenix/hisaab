// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import '../data/models.dart';
import '../data/plan_models.dart';
import 'overspend.dart';
import 'period.dart';

/// Same day N months later; clamps to the month's last day (31 Jan + 1 = 28/29 Feb).
DateTime addMonths(DateTime d, int months) {
  // Work in absolute months so negative steps across a year boundary are right (Jan - 3 = Oct of last year).
  final total = d.year * 12 + (d.month - 1) + months;
  final y = total ~/ 12;
  final m = total % 12 + 1;
  final last = DateTime(y, m + 1, 0).day;
  return DateTime(y, m, d.day > last ? last : d.day, d.hour, d.minute);
}

/// Whole months from a to b (can be negative). 12 Aug -> 12 Nov = 3.
int monthsBetween(DateTime a, DateTime b) {
  var m = (b.year - a.year) * 12 + (b.month - a.month);
  if (b.day < a.day) m -= 1;
  return m;
}

DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

/// Rounds paise up to whole rupees (set-asides read better as ₹590 than ₹589.67).
int ceilRupee(int paise) => ((paise + 99) ~/ 100) * 100;

enum DueState { covered, setAside, due, overdue, ends, none }

/// What you ticked as really set aside for one bill: period (by [monthIndex] of its start) -> paise.
typedef Asides = Map<int, int>;

/// What a payment item means for one period.
class PlanSlot {
  const PlanSlot(this.state, this.reserve, {this.paidHere = 0});
  final DueState state;

  /// Money this item takes out of the period's free-to-spend.
  final int reserve;

  /// Linked payments already logged inside the period.
  final int paidHere;
}

extension PlanItemMath on PlanItem {
  /// When the previous payment happened (or would have), for repeating items.
  DateTime? get lastPaid => repeats ? addMonths(nextDue, -cycleMonths) : null;

  /// Saving up a little each month (not for monthly bills, not for plans that simply end).
  bool get usesSpread => spread && cycleMonths != 1 && renews;

  String get cycleLabel => switch (cycleMonths) {
    0 => 'once',
    1 => 'every month',
    12 => 'every year',
    24 => 'every 2 years',
    _ => 'every $cycleMonths months',
  };

  /// First period that saves towards the next payment: the period after the last payment,
  /// or the period the item was added in if that is later (no pretend savings from before you started).
  DateTime _firstSavingPeriod(int salaryDay) {
    final created = Period.containing(createdAt, salaryDay);
    final lp = lastPaid;
    if (lp != null) {
      final afterPaid = Period.containing(lp, salaryDay).shift(1, salaryDay);
      if (afterPaid.start.isAfter(created.start)) return afterPaid.start;
    }
    return created.start;
  }

  /// When saving towards the next payment begins (start of that month).
  DateTime savingStarts(int salaryDay) => _firstSavingPeriod(salaryDay);

  /// Number of periods that save towards the next payment (including the one it is due in).
  int periodsToSave(int salaryDay) {
    final due = Period.containing(nextDue, salaryDay).start;
    return (monthIndex(due) - monthIndex(_firstSavingPeriod(salaryDay)) + 1).clamp(1, 1200);
  }

  /// Monthly set-aside towards the next payment.
  int monthlyShare(int salaryDay) {
    if (!usesSpread) return paise;
    return ceilRupee(paise ~/ periodsToSave(salaryDay));
  }

  /// Every saving period of the coming payment, oldest first; the last one is the month it is due.
  List<Period> savingPeriods(int salaryDay) {
    final first = Period.containing(_firstSavingPeriod(salaryDay), salaryDay);
    return [for (var k = 0; k < periodsToSave(salaryDay); k++) first.shift(k, salaryDay)];
  }

  /// What was really set aside in [p]: ticked on Plan, or moved with "Set aside done" from a bank
  /// SMS (whichever is more; the tick already includes moves made before it).
  int asideIn(Period p, {List<Entry> linked = const [], Asides asides = const {}}) {
    final moved = linked
        .where((e) => !e.voided && e.link == id && e.kind == EntryKind.spent && p.contains(e.at))
        .fold<int>(0, (a, e) => a + e.paise);
    final tick = asides[monthIndex(p.start)] ?? 0;
    return tick > moved ? tick : moved;
  }

  /// What each saving period puts towards the next payment, by [monthIndex] of its start.
  /// - Months already over: only what was really set aside (an unticked month counts 0).
  /// - This month: what is still needed, spread evenly up to the due month (or more, if you set aside more).
  /// - Later months: the rest, spread evenly. The due month takes whatever is still missing,
  ///   so the bill is never short.
  /// [missedToDue]: this month and later keep the usual share instead, so all that was missed
  /// lands on the due month.
  Map<int, int> asidePlan(
    DateTime now,
    int salaryDay, {
    List<Entry> linked = const [],
    Asides asides = const {},
    bool missedToDue = false,
  }) {
    final ps = savingPeriods(salaryDay);
    final cur = Period.containing(now, salaryDay).start;
    final out = <int, int>{};
    var have = 0;
    for (var k = 0; k < ps.length; k++) {
      final p = ps[k];
      final need = paise - have < 0 ? 0 : paise - have;
      if (k == ps.length - 1) {
        out[monthIndex(p.start)] = need;
        break;
      }
      final int part;
      if (p.start.isBefore(cur)) {
        part = asideIn(p, linked: linked, asides: asides).clamp(0, need);
      } else {
        final even = (missedToDue ? monthlyShare(salaryDay) : ceilRupee(need ~/ (ps.length - k))).clamp(0, need);
        final real = p.start == cur ? asideIn(p, linked: linked, asides: asides) : 0;
        part = (real > even ? real : even).clamp(0, need);
      }
      out[monthIndex(p.start)] = part;
      have += part;
    }
    return out;
  }

  /// What this month should set aside (0 when this month is not a saving month or is the due month).
  int shareNow(
    DateTime now,
    int salaryDay, {
    List<Entry> linked = const [],
    Asides asides = const {},
    bool missedToDue = false,
  }) {
    if (!usesSpread) return 0;
    final cur = Period.containing(now, salaryDay);
    if (cur.contains(nextDue)) return 0;
    final plan = asidePlan(now, salaryDay, linked: linked, asides: asides, missedToDue: missedToDue);
    return plan[monthIndex(cur.start)] ?? 0;
  }

  /// Missed in months already over: what an even spread would have put aside by now, minus what was.
  int missedBefore(DateTime now, int salaryDay, {List<Entry> linked = const [], Asides asides = const {}}) {
    if (!usesSpread) return 0;
    final cur = Period.containing(now, salaryDay).start;
    final past = savingPeriods(salaryDay).where((p) => p.start.isBefore(cur)).toList();
    final real = past.fold(0, (a, p) => a + asideIn(p, linked: linked, asides: asides));
    final expected = (monthlyShare(salaryDay) * past.length).clamp(0, paise);
    return expected > real ? expected - real : 0;
  }

  /// How much is really set aside towards the next payment by [now] (this month's ticks included).
  int readyBy(DateTime now, int salaryDay, {List<Entry> linked = const [], Asides asides = const {}}) {
    if (!usesSpread) return 0;
    final cur = Period.containing(now, salaryDay).start;
    final ps = savingPeriods(salaryDay);
    var sum = 0;
    for (var k = 0; k < ps.length - 1; k++) {
      if (ps[k].start.isAfter(cur)) break;
      sum += asideIn(ps[k], linked: linked, asides: asides);
    }
    return sum.clamp(0, paise);
  }

  /// The same item as it will look after the payments due before [p] are made (for "coming months").
  PlanItem projectedFor(Period p) {
    var it = this;
    var guard = 0;
    while (it.repeats && p.start.isAfter(it.nextDue) && guard++ < 240) {
      it = it.copyWith(nextDue: addMonths(it.nextDue, it.cycleMonths));
    }
    return it;
  }

  PlanSlot slot(
    Period p,
    DateTime now,
    List<Entry> linked,
    int salaryDay, {
    Asides asides = const {},
    bool missedToDue = false,
  }) {
    final paid = linked
        .where((e) => !e.voided && e.link == id && e.kind == EntryKind.spent && p.contains(e.at))
        .fold<int>(0, (a, e) => a + e.paise);
    final today = dayOf(now);
    final current = p.contains(now);
    final overdue = dayOf(nextDue).isBefore(today);

    if (!renews) {
      // Prepaid plan that just ends: covered until then, nothing to save, nothing due.
      if (p.contains(nextDue)) return PlanSlot(DueState.ends, 0, paidHere: paid);
      if (!p.start.isAfter(nextDue)) return PlanSlot(DueState.covered, 0, paidHere: paid);
      return PlanSlot(DueState.none, 0, paidHere: paid);
    }

    if (usesSpread) {
      // Spread items: each saving period takes its part of [asidePlan] (past months only what was
      // really set aside; what was missed is spread over the months left; the due month takes the rest).
      final plan = asidePlan(now, salaryDay, linked: linked, asides: asides, missedToDue: missedToDue);
      final mine = plan[monthIndex(p.start)];
      if (overdue && current) return PlanSlot(DueState.overdue, mine ?? plan.values.last, paidHere: paid);
      if (p.contains(nextDue)) return PlanSlot(DueState.due, mine ?? 0, paidHere: paid);
      if (mine != null) return PlanSlot(DueState.setAside, mine, paidHere: paid);
      // Paid here and already moved on to the next cycle: this period still carried its share of the old one.
      if (paid > 0) {
        return PlanSlot(DueState.due, ceilRupee(paid ~/ (repeats ? cycleMonths : 1)), paidHere: paid);
      }
      return PlanSlot(DueState.none, 0, paidHere: paid);
    }

    // Pay-when-due items: the whole amount lands in the period it's due (or was paid).
    if (overdue && current) return PlanSlot(DueState.overdue, paise + paid, paidHere: paid);
    if (p.contains(nextDue)) return PlanSlot(DueState.due, paise + paid, paidHere: paid);
    if (paid > 0) return PlanSlot(DueState.due, paid, paidHere: paid);
    final lp = lastPaid;
    if (lp != null && cycleMonths > 1 && !p.end.isAfter(nextDue) && p.end.isAfter(lp)) {
      return PlanSlot(DueState.covered, 0);
    }
    return PlanSlot(DueState.none, 0);
  }
}

/// Months since year 0 (for counting periods by their start month).
int monthIndex(DateTime d) => d.year * 12 + d.month - 1;

extension GoalMath on PlanItem {
  int savedFrom(List<Entry> entries) =>
      entries.where((e) => !e.voided && e.link == id && e.kind == EntryKind.moved).fold(0, (a, e) => a + e.paise);

  /// Suggested monthly saving to hit the goal by its date.
  int perMonthNeeded(List<Entry> entries, DateTime now) {
    final left = paise - savedFrom(entries);
    if (left <= 0) return 0;
    final months = (monthsBetween(dayOf(now), dayOf(nextDue)) + 1).clamp(1, 1200);
    return ceilRupee(left ~/ months);
  }
}

/// The whole money picture for one period.
///
/// Built from one list of per-day flows ([days]), so the month totals, "safe to spend today"
/// and the overspend log can never disagree.
class MonthPicture {
  MonthPicture({
    required this.start,
    required this.days,
    required this.today,
    required this.current,
    required this.income,
    required this.committed,
    required this.saveTarget,
    required this.saved,
    required this.rollover,
  }) : received = _sum(days, (d) => d.received),
       spent = _sum(days, (d) => d.spent),
       deposits = _sum(days, (d) => d.deposits);

  /// First day of the period.
  final DateTime start;

  /// One entry per day of the period, in order.
  final List<DayFlow> days;

  /// Index of the last day measured so far: today for the current period, the last day for a past one,
  /// -1 for a period that hasn't started.
  final int today;

  /// True when today falls inside this period.
  final bool current;

  final int income;
  final int committed; // bills + set-asides
  final int saveTarget;
  final int saved; // actually moved to savings this period
  final bool rollover;

  /// Extra money in this period, on top of the monthly income.
  final int received;

  /// Day-to-day spending (not plan payments).
  final int spent;

  /// Deposits paid this period (room, purifier): money out now, back when you leave.
  final int deposits;

  static int _sum(List<DayFlow> days, int Function(DayFlow) f) => days.fold(0, (a, d) => a + f(d));

  int get daysTotal => days.length;
  int get daysLeft => current ? daysTotal - today : 0; // including today
  int get spentToday => current ? days[today].spent : 0;

  int get moneyIn => income + received;
  int get savingsBucket => saved > saveTarget ? saved : saveTarget;
  int get freeToSpend => moneyIn - committed - savingsBucket;
  int get left => freeToSpend - spent - deposits;

  /// How far past the plan you are (0 when you're within it).
  int get overBy => left < 0 ? -left : 0;

  int _safeOn(int i) => safeAmountOn(days: days, i: i, today: today, freeToSpend: freeToSpend, rollover: rollover);

  /// Safe to spend today, before today's spending.
  int get todayAllowance => daysLeft <= 0 ? 0 : _safeOn(today);

  int get todayLeft => todayAllowance - spentToday;

  /// Every day measured so far, each against its own safe amount (oldest first).
  List<DayCheck> get dayChecks => [
    for (var i = 0; i <= today && i < daysTotal; i++)
      DayCheck(day: DateTime(start.year, start.month, start.day + i), spent: days[i].spent, safe: _safeOn(i)),
  ];
}
