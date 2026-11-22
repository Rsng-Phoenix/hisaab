// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'plan_math.dart';

/// The lines of a month's sum: money in, minus each way it went out.
enum Line { moneyIn, committed, savings, people, deposits, spent }

/// One amount inside a [Line]: an entry, a shared bill, a plan item, or the monthly income.
///
/// [AppState.picture] adds these up for its totals and [Breakdown] lists them, so a dropdown
/// always adds up to the line it opens from.
class Part {
  const Part({
    required this.line,
    required this.title,
    required this.paise,
    required this.at,
    this.category = '',
    this.entryGid,
    this.due,
    this.paidHere = 0,
    this.nextDue,
  });

  final Line line;
  final String title;

  /// Signed for [Line.people]: positive when money went to people, negative when they paid for you.
  final int paise;
  final DateTime at;
  final String category;

  /// The ledger entry behind this part, when there is one (opens its detail).
  final String? entryGid;

  /// Plan items only: what the item means this month, what was paid, and when it is next due.
  final DueState? due;
  final int paidHere;
  final DateTime? nextDue;
}

/// Parts with the same name (or category, for spending), added up.
class PartGroup {
  PartGroup(this.label, this.parts) : total = parts.fold(0, (a, x) => a + x.paise);
  final String label;
  final List<Part> parts;
  final int total;

  Part get first => parts.first;
}

/// Everything that makes up one month's picture, ready to list line by line.
class Breakdown {
  Breakdown(this.parts);
  final List<Part> parts;

  Iterable<Part> of(Line f) => parts.where((x) => x.line == f);

  int total(Line f) => of(f).fold(0, (a, x) => a + x.paise);

  /// Spending by category; plan items one by one; everything else by name. Biggest first.
  List<PartGroup> groups(Line f) {
    final byKey = <String, List<Part>>{};
    for (final x in of(f)) {
      final key = switch (f) {
        Line.spent => x.category,
        Line.committed => '${x.title}\u0000${byKey.length}', // never merged
        _ => x.title,
      };
      byKey.putIfAbsent(key, () => []).add(x);
    }
    final out = [
      for (final e in byKey.entries)
        PartGroup(f == Line.committed ? e.value.first.title : e.key, e.value..sort((a, b) => b.at.compareTo(a.at))),
    ];
    out.sort((a, b) => b.total.abs().compareTo(a.total.abs()));
    return out;
  }
}
