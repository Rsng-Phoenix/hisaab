// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import '../data/people_models.dart';

/// Turns a split setup into exact paise per person. Always sums to [total] (rounding goes to the first people).
/// Returns null when the numbers don't add up (exact amounts or percentages that miss the total).
Map<String, int>? computeShares(int total, SplitConfig c) {
  final people = c.people;
  if (people.isEmpty || total <= 0) return null;
  switch (c.mode) {
    case SplitMode.equal:
      return _spread(total, {for (final p in people) p: 1});
    case SplitMode.shares:
      final units = {for (final p in people) p: (c.values[p] ?? 1)};
      if (units.values.every((u) => u <= 0)) return null;
      return _spread(total, units..removeWhere((_, u) => u <= 0));
    case SplitMode.percent:
      // values are percent x 100 (e.g. 33.33% = 3333)
      final sum = people.fold<int>(0, (a, p) => a + (c.values[p] ?? 0));
      if (sum != 10000) return null;
      return _spread(total, {for (final p in people) p: c.values[p] ?? 0}..removeWhere((_, v) => v <= 0));
    case SplitMode.exact:
      final m = {for (final p in people) p: c.values[p] ?? 0};
      if (m.values.fold<int>(0, (a, v) => a + v) != total) return null;
      return m..removeWhere((_, v) => v <= 0);
  }
}

/// Splits [total] in proportion to [weights]; leftover paise go one each to the first people.
Map<String, int> _spread(int total, Map<String, int> weights) {
  final sum = weights.values.fold<int>(0, (a, w) => a + w);
  final out = <String, int>{};
  var given = 0;
  for (final e in weights.entries) {
    final v = total * e.value ~/ sum;
    out[e.key] = v;
    given += v;
  }
  var left = total - given;
  for (final k in weights.keys) {
    if (left <= 0) break;
    out[k] = out[k]! + 1;
    left--;
  }
  return out;
}

/// What each person owes each other person, from a list of deals.
/// `debts[a][b]` = how much a owes b before netting.
Map<String, Map<String, int>> grossDebts(Iterable<Deal> deals) {
  final d = <String, Map<String, int>>{};
  for (final deal in deals) {
    if (deal.voided) continue;
    deal.shares.forEach((who, paise) {
      if (who == deal.payer || paise == 0) return;
      final row = d.putIfAbsent(who, () => {});
      row[deal.payer] = (row[deal.payer] ?? 0) + paise;
    });
  }
  return d;
}

class Transfer {
  const Transfer(this.from, this.to, this.paise);
  final String from;
  final String to;
  final int paise;

  @override
  String toString() => '$from->$to:$paise';
}

/// Pairwise netting: if A owes B 8k and B owes A 2k, A pays B 6k. One transfer per pair at most.
List<Transfer> pairwise(Iterable<Deal> deals) {
  final d = grossDebts(deals);
  final keys = <String>{...d.keys, for (final r in d.values) ...r.keys}.toList()..sort();
  final out = <Transfer>[];
  for (var i = 0; i < keys.length; i++) {
    for (var j = i + 1; j < keys.length; j++) {
      final a = keys[i], b = keys[j];
      final net = (d[a]?[b] ?? 0) - (d[b]?[a] ?? 0);
      if (net > 0) out.add(Transfer(a, b, net));
      if (net < 0) out.add(Transfer(b, a, -net));
    }
  }
  return out;
}

/// Net position of everyone: positive = gets money back, negative = needs to pay.
Map<String, int> netPositions(Iterable<Deal> deals) {
  final n = <String, int>{};
  for (final t in pairwise(deals)) {
    n[t.from] = (n[t.from] ?? 0) - t.paise;
    n[t.to] = (n[t.to] ?? 0) + t.paise;
  }
  n.removeWhere((_, v) => v == 0);
  return n;
}

/// "Simplify balances": the fewest payments that settle everyone (largest debtor pays largest creditor).
List<Transfer> simplify(Map<String, int> net) {
  final givers = net.entries.where((e) => e.value < 0).map((e) => MapEntry(e.key, -e.value)).toList();
  final takers = net.entries.where((e) => e.value > 0).map((e) => MapEntry(e.key, e.value)).toList();
  final out = <Transfer>[];
  while (givers.isNotEmpty && takers.isNotEmpty) {
    givers.sort((a, b) => b.value.compareTo(a.value));
    takers.sort((a, b) => b.value.compareTo(a.value));
    final g = givers.first, t = takers.first;
    final amt = g.value < t.value ? g.value : t.value;
    out.add(Transfer(g.key, t.key, amt));
    givers[0] = MapEntry(g.key, g.value - amt);
    takers[0] = MapEntry(t.key, t.value - amt);
    givers.removeWhere((e) => e.value == 0);
    takers.removeWhere((e) => e.value == 0);
  }
  return out;
}

/// Your balance with one person across every deal you share (positive = they owe you).
int balanceWith(String person, Iterable<Deal> deals) {
  var b = 0;
  for (final d in deals) {
    b += d.owes(person, me) - d.owes(me, person);
  }
  return b;
}
