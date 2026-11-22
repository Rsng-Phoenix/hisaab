// Hisaab - personal money ledger. (c) 2026 BlackWolf.

/// How many past months the overspend log looks back at most.
const overspendHistoryMonths = 24;

/// Money that left on one day of a period, split the way the month sum counts it.
class DayFlow {
  const DayFlow({this.received = 0, this.spent = 0, this.people = 0, this.deposits = 0});

  /// Extra money in that day (refunds, family support), on top of the monthly income.
  /// Summed into the month's total; the safe amount counts it for the whole month.
  final int received;

  /// Your own day-to-day spending (plan payments are not in here).
  final int spent;

  /// Net money with people that day (paid for others minus what came back). Can be negative.
  final int people;

  /// Deposits paid that day (they come back later).
  final int deposits;

  /// Money that is not your own spending but still leaves the month's free money.
  int get other => people + deposits;

  static const zero = DayFlow();
}

/// The safe amount for day [i] of a period, before that day's own spending.
///
/// This is the one rule Home's "Safe to spend today" and the overspend log both use:
/// - no rollover: the same share every day ([freeToSpend] / days in the period);
/// - rollover: what is still free, spread over the days left (day [i] included).
///   Free = the month's [freeToSpend] (income + money received this month - bills, set-asides, savings).
///   Already gone = own spending on earlier days + people and deposits up to and including day [i]
///   + anything dated after [today] (already logged, so already promised).
///   For day [i] == [today] this is exactly Home's "free to spend minus everything else, over the days left".
///
/// Money received counts for the whole month, like the salary: the month is one pot, and imported
/// income often has no exact day.
///
/// Only your own spending is judged against the safe amount. Money for people and deposits lower
/// the safe amount instead of counting as the day's spending, because they come back.
int safeAmountOn({
  required List<DayFlow> days,
  required int i,
  required int today,
  required int freeToSpend,
  required bool rollover,
}) {
  final total = days.length;
  if (total == 0 || i < 0 || i >= total) return 0;
  if (!rollover) return freeToSpend ~/ total;
  var gone = 0;
  for (var j = 0; j < total; j++) {
    final d = days[j];
    if (j < i || j > today) {
      gone += d.spent + d.other;
    } else if (j == i) {
      gone += d.other;
    }
  }
  final a = (freeToSpend - gone) ~/ (total - i);
  return a < 0 ? 0 : a;
}

/// One day measured against its safe amount.
class DayCheck {
  const DayCheck({required this.day, required this.spent, required this.safe});
  final DateTime day;
  final int spent;
  final int safe;

  bool get isOver => spent > safe;

  /// How far past the safe amount (0 when within it).
  int get over => isOver ? spent - safe : 0;
}

/// A month's end result (or the result so far, for the current month).
class MonthOutcome {
  const MonthOutcome({required this.label, required this.start, required this.left, required this.current});
  final String label;
  final DateTime start;

  /// Same number as Home and Activity: money in minus everything out. Negative = over.
  final int left;
  final bool current;

  bool get isOver => left < 0;
  int get overBy => isOver ? -left : 0;
}

/// The month's daily checks, summed once so the Home card and the log sheet show the same totals.
class OverspendLog {
  OverspendLog(this.checks)
    : overDays = [
        for (final c in checks.reversed)
          if (c.isOver) c,
      ];

  /// Every day measured so far, oldest first.
  final List<DayCheck> checks;

  /// Days that went past their safe amount, newest first.
  final List<DayCheck> overDays;

  int get measured => checks.length;
  int get count => overDays.length;
  int get totalOver => overDays.fold(0, (a, c) => a + c.over);
}
