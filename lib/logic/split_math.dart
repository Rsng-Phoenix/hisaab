// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import '../data/split.dart';

/// Turns what was typed on the split screen into exact paise per person, always adding up to
/// [total] (spare paise go one each to the first people). Null when it can't add up: amounts that
/// miss the total, percents that miss 100, or nobody picked.
///
/// [weights]: paise per person ([SplitMode.amount]), parts ([SplitMode.share]) or percent x 100
/// ([SplitMode.percent]). Only people in [people] count.
Map<String, int>? computeShares(int total, SplitMode mode, List<String> people, Map<String, int> weights) {
  if (people.isEmpty || total <= 0) return null;
  final w = {for (final p in people) p: weights[p] ?? 0}..removeWhere((_, v) => v < 0);
  switch (mode) {
    case SplitMode.amount:
      if (w.values.fold<int>(0, (a, v) => a + v) != total) return null;
      return w..removeWhere((_, v) => v == 0);
    case SplitMode.share:
      w.removeWhere((_, v) => v == 0);
      if (w.isEmpty) return null;
      return spread(total, w);
    case SplitMode.percent:
      if (w.values.fold<int>(0, (a, v) => a + v) != 10000) return null;
      return spread(total, w..removeWhere((_, v) => v == 0));
  }
}

/// Equal parts for everyone in [people].
Map<String, int> equalShares(int total, List<String> people) =>
    people.isEmpty || total <= 0 ? {} : spread(total, {for (final p in people) p: 1});

/// Splits [total] in proportion to [weights]; spare paise go one each to the first people.
Map<String, int> spread(int total, Map<String, int> weights) {
  final sum = weights.values.fold<int>(0, (a, w) => a + w);
  if (sum <= 0) return {};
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

/// One payment that settles (part of) a pair: [from] pays [to] [paise].
class Transfer {
  const Transfer(this.from, this.to, this.paise);
  final String from;
  final String to;
  final int paise;

  @override
  String toString() => '$from->$to:$paise';
}

/// Signed balance between every pair, from bills and payments. `of(a, b) > 0` means a owes b.
class Balances {
  Balances(Iterable<Bill> bills, Iterable<Pay> pays) {
    for (final b in bills) {
      if (b.deleted) continue;
      b.shares.forEach((who, paise) {
        if (who != b.payer) _add(who, b.payer, paise);
      });
    }
    for (final p in pays) {
      if (!p.deleted && p.from != p.to) _add(p.from, p.to, -p.paise);
    }
  }

  /// Key "a|b" with a < b; value > 0 means a owes b.
  final _net = <String, int>{};

  void _add(String debtor, String creditor, int paise) {
    if (debtor.compareTo(creditor) < 0) {
      _net['$debtor|$creditor'] = (_net['$debtor|$creditor'] ?? 0) + paise;
    } else {
      _net['$creditor|$debtor'] = (_net['$creditor|$debtor'] ?? 0) - paise;
    }
  }

  /// How much [a] owes [b] (negative: [b] owes [a]).
  int of(String a, String b) {
    if (a == b) return 0;
    return a.compareTo(b) < 0 ? (_net['$a|$b'] ?? 0) : -(_net['$b|$a'] ?? 0);
  }

  /// Who pays whom, one payment per pair at most (PhonePe with "simplify" off).
  List<Transfer> get pairs => [
    for (final e in _net.entries)
      if (e.value != 0)
        e.value > 0
            ? Transfer(e.key.split('|')[0], e.key.split('|')[1], e.value)
            : Transfer(e.key.split('|')[1], e.key.split('|')[0], -e.value),
  ]..sort((a, b) => b.paise.compareTo(a.paise));

  /// Each person's position: above 0 gets money back, below 0 has to pay. Adds up to 0.
  Map<String, int> get net {
    final n = <String, int>{};
    for (final t in pairs) {
      n[t.from] = (n[t.from] ?? 0) - t.paise;
      n[t.to] = (n[t.to] ?? 0) + t.paise;
    }
    return n..removeWhere((_, v) => v == 0);
  }

  /// Fewest payments that settle everyone (largest payer pays largest receiver first).
  List<Transfer> get simplified {
    final givers = [
      for (final e in net.entries)
        if (e.value < 0) MapEntry(e.key, -e.value),
    ];
    final takers = [
      for (final e in net.entries)
        if (e.value > 0) MapEntry(e.key, e.value),
    ];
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
}

/// How one pair's balance is made up, line by line (the "Pair check" in the report). Every
/// amount is positive; [owes] is the result (> 0: [a] owes [b]).
class PairCheck {
  PairCheck(this.a, this.b, Iterable<Bill> bills, Iterable<Pay> pays) {
    for (final x in bills) {
      if (x.deleted) continue;
      if (x.payer == b) aShareOfB += x.shareOf(a);
      if (x.payer == a) bShareOfA += x.shareOf(b);
    }
    for (final p in pays) {
      if (p.deleted) continue;
      if (p.from == a && p.to == b) aPaidB += p.paise;
      if (p.from == b && p.to == a) bPaidA += p.paise;
    }
  }

  final String a, b;

  /// a's part of bills b paid (a owes more).
  int aShareOfB = 0;

  /// b's part of bills a paid (a owes less).
  int bShareOfA = 0;

  /// Money a gave b (a owes less) and b gave a (a owes more).
  int aPaidB = 0, bPaidA = 0;

  int get owes => aShareOfB - bShareOfA - aPaidB + bPaidA;

  bool get empty => aShareOfB == 0 && bShareOfA == 0 && aPaidB == 0 && bPaidA == 0;
}
