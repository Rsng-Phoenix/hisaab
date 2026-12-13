// Hisaab - personal money ledger. (c) 2026 BlackWolf.

/// Reads "who owes whom" from the text of split-app screenshots (PhonePe group balance summary,
/// Splitwise-style wording). Pure Dart: the phone's text reader turns the picture into lines, this
/// turns the lines into amounts. Only lines that involve you are kept; debts between other people
/// in the group are skipped. New wordings are one more row in [_patterns].
library;

/// One person's balance with you, as the screenshot states it.
class SplitBalance {
  const SplitBalance({required this.name, required this.paise, required this.theyOweYou, this.seen = 1});

  final String name;
  final int paise;

  /// True: they owe you. False: you owe them.
  final bool theyOweYou;

  /// How many lines said the same thing (the same debt shows in more than one place).
  final int seen;
}

/// A wording, its money group and name group, and which way the money goes.
typedef _Pattern = ({RegExp re, bool theyOweYou});

const _amt = r'(?:₹|Rs\.?|INR|\?)?\s*([\d][\d,]*(?:\.\d{1,2})?)';
const _name = r"([A-Za-z][A-Za-z .'\-]{0,40}?)";

RegExp _r(String s) => RegExp('^$s\\s*\$', caseSensitive: false);

final List<_Pattern> _patterns = [
  // PhonePe group: "You need to pay ₹8,712 to Asha" / "You get back ₹4,924 from Ravi More"
  (re: _r('you need to pay\\s*$_amt\\s*to\\s+$_name'), theyOweYou: false),
  (re: _r('you get back\\s*$_amt\\s*from\\s+$_name'), theyOweYou: true),
  // ... and the same debt under the other person: "Asha gets back ₹8,712 from You"
  (re: _r('$_name\\s+gets back\\s*$_amt\\s*from\\s+you'), theyOweYou: false),
  (re: _r('$_name\\s+needs? to pay\\s*$_amt\\s*to\\s+you'), theyOweYou: true),
  // Splitwise-style: "You owe Asha ₹200" / "Asha owes you ₹200"
  (re: _r('you owe\\s+$_name\\s+$_amt'), theyOweYou: false),
  (re: _r('$_name\\s+owes you\\s+$_amt'), theyOweYou: true),
];

/// Every balance with you found in [lines] (one screenshot or several, in any order).
/// The same person seen in two places is counted once. If a person shows up both ways (a debt
/// listed under each side), the two are netted.
List<SplitBalance> readSplitLines(Iterable<String> lines) {
  final found = <String, ({String name, int paise, bool theyOweYou, int seen})>{};
  final clean = [for (final l in lines) l.replaceAll(RegExp(r'\s+'), ' ').trim()].where((l) => l.isNotEmpty).toList();
  // A sentence can be cut over two lines by the text reader: try each line, then each line + the next.
  for (var i = 0; i < clean.length; i++) {
    for (final text in [clean[i], if (i + 1 < clean.length) '${clean[i]} ${clean[i + 1]}']) {
      final hit = _match(text);
      if (hit == null) continue;
      final key = '${hit.name.toLowerCase()}|${hit.theyOweYou}';
      final had = found[key];
      if (had == null) {
        found[key] = (name: hit.name, paise: hit.paise, theyOweYou: hit.theyOweYou, seen: 1);
      } else if (had.paise == hit.paise) {
        found[key] = (name: had.name, paise: had.paise, theyOweYou: had.theyOweYou, seen: had.seen + 1);
      }
      break; // this line is used; don't read it again joined with the next
    }
  }
  // Net people who show up both ways.
  final byName = <String, List<({String name, int paise, bool theyOweYou, int seen})>>{};
  for (final v in found.values) {
    (byName[v.name.toLowerCase()] ??= []).add(v);
  }
  final out = <SplitBalance>[];
  for (final group in byName.values) {
    final net = group.fold(0, (a, v) => a + (v.theyOweYou ? v.paise : -v.paise));
    if (net == 0) continue;
    final seen = group.fold(0, (a, v) => a + v.seen);
    out.add(SplitBalance(name: group.first.name, paise: net.abs(), theyOweYou: net > 0, seen: seen));
  }
  out.sort((a, b) => b.paise.compareTo(a.paise));
  return out;
}

({String name, int paise, bool theyOweYou})? _match(String text) {
  for (final p in _patterns) {
    final m = p.re.firstMatch(text);
    if (m == null) continue;
    // The name comes first or second depending on the wording; the money is the group with digits.
    final a = m[1]!, b = m[2]!;
    final aIsMoney = RegExp(r'^[\d,.]+$').hasMatch(a);
    final money = aIsMoney ? a : b;
    final name = _tidyName(aIsMoney ? b : a);
    final paise = _toPaise(money);
    if (name.isEmpty || paise <= 0 || name.toLowerCase() == 'you') continue;
    return (name: name, paise: paise, theyOweYou: p.theyOweYou);
  }
  return null;
}

String _tidyName(String s) => s
    .replaceAll(RegExp(r'[^A-Za-z .\x27\-]'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim()
    .replaceAll(RegExp(r'[ .\-]+$'), '');

int _toPaise(String s) {
  final clean = s.replaceAll(',', '');
  final parts = clean.split('.');
  final whole = int.tryParse(parts[0]) ?? 0;
  final frac = parts.length > 1 && parts[1].isNotEmpty ? int.parse('${parts[1]}0'.substring(0, 2)) : 0;
  return whole * 100 + frac;
}
