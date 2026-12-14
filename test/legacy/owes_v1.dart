// Hisaab - personal money ledger. (c) 2026 BlackWolf.
// Kept only for tests: the Owes me code used until 14 Dec 2026, so the move into the split book
// can be checked against what it really wrote.
import 'dart:convert';
import 'dart:math' as math;

import 'package:hisaab/data/models.dart';
import 'package:hisaab/data/money.dart';
import 'package:hisaab/data/owe.dart';
import 'package:hisaab/data/store.dart';
import 'package:hisaab/logic/split_reader.dart';
import 'package:hisaab/state/app_state.dart';

/// How the other side of a payment looks in bank SMS: the UPI ID in the note, or the name the bank
/// gave (only for entries that came from an SMS). Null for plain labels like "UPI payment".
String? payeeOf(Entry e) {
  final upi = RegExp(r'[\w.\-]+@[\w.]+').firstMatch(e.note)?[0];
  if (upi != null) return upi.toLowerCase();
  if (!e.note.startsWith('From ')) return null;
  return payeeName(e.title);
}

/// "name:asha soni" for a real name; null for the plain labels used when the SMS has no name.
String? payeeName(String title) {
  const plain = {'upi payment', 'bank payment', 'money received', 'bank charges'};
  final t = title.trim().toLowerCase();
  return t.isEmpty || plain.contains(t) ? null : 'name:$t';
}

/// The Owes me tab: per person, what they owe you, their money you keep, and what you borrowed from
/// them. Kept as one small setting. A payment marked "for someone" also carries the amount on its
/// ledger entry ([Entry.others]), so it never counts as your spending or income.
extension Owes on AppState {
  static const _key = 'owes';

  /// Biggest first.
  List<Owe> get owes {
    final raw = setting(_key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = (jsonDecode(raw) as List).map((x) => Owe.fromJson(Map<String, Object?>.from(x as Map))).toList();
      return list..sort((a, b) => (b.paise + b.theirs).compareTo(a.paise + a.theirs));
    } catch (_) {
      return const [];
    }
  }

  /// Everyone together: what they owe you.
  int get owedTotal => owes.fold(0, (a, o) => a + o.paise);

  /// Everyone together: what you borrowed and will return.
  int get youOweTotal => owes.fold(0, (a, o) => a + o.back);

  /// Everyone together: their money in your account (kept + to return).
  int get theirsTotal => owes.fold(0, (a, o) => a + o.theirs);

  /// Names used before, most recent first (tap to fill the name).
  List<String> get oweNames {
    final seen = <String>{};
    final recent = [...owes]..sort((a, b) => _lastTouch(b).compareTo(_lastTouch(a)));
    return [
      for (final o in recent)
        if (seen.add(o.name.toLowerCase())) o.name,
    ];
  }

  static DateTime _lastTouch(Owe o) => o.moves.isEmpty ? o.at : o.moves.last.at;

  /// The person whose payments look like [payee] in SMS (learned from earlier payments).
  Owe? oweForPayee(String? payee) {
    if (payee == null) return null;
    for (final o in owes) {
      if (o.payees.contains(payee)) return o;
    }
    return null;
  }

  Owe? oweNamed(String name) {
    final key = name.trim().toLowerCase();
    for (final o in owes) {
      if (o.name.toLowerCase() == key) return o;
    }
    return null;
  }

  /// "Someone owes me": adds a new note, or updates the one with the same id. Same name again adds to it.
  Future<void> saveOwe({String? id, required String name, required int paise}) async {
    final list = [...owes];
    final clean = name.trim();
    final i = id == null ? -1 : list.indexWhere((o) => o.id == id);
    if (i >= 0) {
      list[i] = list[i].apply(_move('Changed by hand', paise: paise - list[i].paise)).copyWith(name: clean);
    } else {
      final same = list.indexWhere((o) => o.name.toLowerCase() == clean.toLowerCase());
      if (same >= 0) {
        list[same] = list[same].apply(_move('Noted', paise: paise));
      } else {
        list.add(Owe(id: newGid(), name: clean, paise: 0, at: now()).apply(_move('Noted', paise: paise)));
      }
    }
    await _write(list);
  }

  /// The edit sheet: set all three amounts at once (recorded as one change by hand).
  Future<void> setOwe({String? id, required String name, required int paise, int held = 0, int back = 0}) async {
    final list = [...owes];
    final clean = name.trim();
    var i = id == null ? -1 : list.indexWhere((o) => o.id == id);
    if (i < 0) i = list.indexWhere((o) => o.name.toLowerCase() == clean.toLowerCase());
    final before = i >= 0 ? list[i] : Owe(id: newGid(), name: clean, paise: 0, at: now());
    final after = before
        .apply(
          _move('Changed by hand', paise: paise - before.paise, held: held - before.held, back: back - before.back),
        )
        .copyWith(name: clean);
    if (i >= 0) {
      list[i] = after;
    } else {
      list.add(after);
    }
    await _write(list);
  }

  /// "Paid back" on the tab: what they owe goes to zero. Returns the note as it was, for Undo.
  Future<Owe?> settleOwe(String id) async {
    final list = [...owes];
    final i = list.indexWhere((o) => o.id == id);
    if (i < 0) return null;
    final before = list[i];
    final after = before.apply(_move('Paid back', paise: -before.paise));
    if (after.empty) {
      list.removeAt(i); // nothing left either way: the note goes (Undo puts it back)
    } else {
      list[i] = after;
    }
    await _write(list);
    return before;
  }

  /// Undo for [settleOwe] / [removeOwe]: puts the note back exactly as it was.
  Future<void> restoreOwe(Owe o) => _write([...owes.where((x) => x.id != o.id), o]);

  /// Deletes the person and their history.
  Future<void> removeOwe(String id) => _write(owes.where((o) => o.id != id).toList());

  // ---------------- payments for / from someone ----------------

  /// What paying [paise] for [name] does, in plain words (shown before saving).
  String payForPreview(String name, int paise) {
    final d = _payDeltas(oweNamed(name), paise);
    final who = name.trim().isEmpty ? 'They' : name.trim();
    return [
      if (d.back < 0) '${rupees(-d.back)} off what you owe $who',
      if (d.held < 0) '${rupees(-d.held)} out of $who\'s money with you',
      if (d.paise > 0) '$who owes you ${rupees(d.paise)} more',
    ].join(' · ');
  }

  /// You paid (part of) [e] for other people. [shares] is name -> their part. Replaces any earlier
  /// split of the same payment. Paying for someone whose money you keep comes out of their money
  /// (what you borrowed first); anything beyond that, they owe you.
  Future<Entry> payFor(Entry e, Map<String, int> shares) async {
    final list = _withoutGid([...owes], e.gid);
    var total = 0;
    for (final s in shares.entries) {
      final name = s.key.trim();
      if (name.isEmpty || s.value <= 0) continue;
      final i = _indexFor(list, name);
      final d = _payDeltas(list[i], s.value);
      list[i] = list[i].apply(
        OweMove(at: e.at, what: 'Paid for them · ${e.title}', gid: e.gid, paise: d.paise, held: d.held, back: d.back),
      );
      total += s.value;
    }
    // Paid to one person: next time money goes to the same UPI ID / name, ask about them directly.
    if (shares.length == 1) _learnPayee(list, shares.keys.single, payeeOf(e));
    await _write(list);
    return revise(e.copyWith(others: math.min(total, e.paise)));
  }

  /// Money in [e] came from [name] ([paise] of it): paying back, their money to keep, or a loan.
  /// That part is not your income, except a payback of money you had counted as your own spending
  /// (noted by hand or from a split app): that part comes back to your month ([paybackRefund]).
  Future<Entry> takeFrom(Entry e, String name, int paise, OweIn how) async {
    final list = _withoutGid([...owes], e.gid);
    final i = _indexFor(list, name.trim());
    final o = list[i];
    final OweMove m;
    var refund = 0;
    switch (how) {
      case OweIn.back:
        final off = math.min(o.paise, paise);
        refund = math.min(off, o.counted);
        m = OweMove(
          at: e.at,
          what: 'Paid back · ${e.title}',
          gid: e.gid,
          paise: -off,
          held: paise - off,
          refund: refund,
        );
      case OweIn.keep:
        m = OweMove(at: e.at, what: 'Their money to keep', gid: e.gid, held: paise);
      case OweIn.borrow:
        m = OweMove(at: e.at, what: 'Borrowed', gid: e.gid, back: paise);
    }
    list[i] = o.apply(m);
    _learnPayee(list, name.trim(), payeeOf(e));
    await _write(list);
    return revise(e.copyWith(others: math.min(paise - refund, e.paise)));
  }

  /// How much of [paise] paid back by [name] goes back into your month: the part of what they owe
  /// that you had counted as your own spending. The rest is not income.
  int paybackRefund(String name, int paise) {
    final o = oweNamed(name);
    if (o == null) return 0;
    return math.min(math.min(o.paise, paise), o.counted);
  }

  /// "All mine": takes [e] back out of everyone's amounts.
  Future<Entry> clearOthers(Entry e) async {
    await dropOthersOf(e.gid);
    return revise(e.copyWith(others: 0));
  }

  /// Takes every change made by entry [gid] back out (used when it is voided or re-split).
  Future<void> dropOthersOf(String gid) async {
    final before = owes;
    if (!before.any((o) => o.moves.any((m) => m.gid == gid))) return;
    await _write(_withoutGid([...before], gid));
  }

  /// Who [gid] was for, with each person's part (for the entry view).
  List<({String name, OweMove move})> othersOf(String gid) => [
    for (final o in owes)
      for (final m in o.moves)
        if (m.gid == gid) (name: o.name, move: m),
  ];

  /// The person most likely paying back: the one this payer is known to be, or else the only
  /// person who owes exactly [paise].
  Owe? paybackMatch(int paise, {String? payee}) {
    final known = oweForPayee(payee);
    if (known != null) return known;
    final hits = owes.where((o) => o.paise == paise).toList();
    return hits.length == 1 ? hits.single : null;
  }

  // ---------------- screenshots from split apps ----------------

  /// What [found] would change, person by person (shown before applying). Names are matched to
  /// people already here: same name, or the same first name when only one person has it.
  List<({SplitBalance found, Owe? person})> splitPreview(List<SplitBalance> found) => [
    for (final f in found) (found: f, person: _matchName(f.name)),
  ];

  /// Sets each person's "owes you" / "you owe them" to what the split app says (it is the record
  /// there). Money of theirs you keep is not in split apps, so it is left alone. Never adds twice:
  /// importing the same screenshots again changes nothing.
  Future<int> applySplit(List<SplitBalance> found, {String source = 'split app'}) async {
    final list = [...owes];
    var changed = 0;
    for (final f in found) {
      final match = _matchName(f.name);
      var i = match == null ? -1 : list.indexWhere((o) => o.id == match.id);
      if (i < 0) {
        list.add(Owe(id: newGid(), name: f.name, paise: 0, at: now()));
        i = list.length - 1;
      }
      final o = list[i];
      final paise = f.theyOweYou ? f.paise : 0;
      final back = f.theyOweYou ? 0 : f.paise;
      if (o.paise == paise && o.back == back) continue;
      list[i] = o.apply(_move('From $source', paise: paise - o.paise, back: back - o.back));
      changed++;
    }
    await _write(list);
    return changed;
  }

  Owe? _matchName(String name) {
    final exact = oweNamed(name);
    if (exact != null) return exact;
    String first(String n) => n.trim().split(RegExp(r'\s+')).first.toLowerCase();
    final hits = owes.where((o) => first(o.name) == first(name)).toList();
    return hits.length == 1 ? hits.single : null;
  }

  void _learnPayee(List<Owe> list, String name, String? payee) {
    if (payee == null) return;
    for (var j = 0; j < list.length; j++) {
      final o = list[j];
      final has = o.payees.contains(payee);
      final mine = o.name.toLowerCase() == name.toLowerCase();
      if (mine && !has) list[j] = o.copyWith(payees: [...o.payees, payee]);
      if (!mine && has) {
        // The same UPI ID now belongs to someone else.
        list[j] = o.copyWith(payees: o.payees.where((p) => p != payee).toList());
      }
    }
  }

  // ---------------- inside ----------------

  ({int paise, int held, int back}) _payDeltas(Owe? o, int x) {
    final back = math.min(o?.back ?? 0, x);
    final held = math.min(o?.held ?? 0, x - back);
    return (paise: x - back - held, held: -held, back: -back);
  }

  /// Index of [name] in [list], adding the person when new.
  int _indexFor(List<Owe> list, String name) {
    final i = list.indexWhere((o) => o.name.toLowerCase() == name.toLowerCase());
    if (i >= 0) return i;
    list.add(Owe(id: newGid(), name: name, paise: 0, at: now()));
    return list.length - 1;
  }

  /// [list] with every change from [gid] taken back out exactly. People left with nothing go.
  List<Owe> _withoutGid(List<Owe> list, String gid) {
    final out = <Owe>[];
    for (final o in list) {
      final mine = o.moves.where((m) => m.gid == gid);
      if (mine.isEmpty) {
        out.add(o);
        continue;
      }
      final next = o.copyWith(
        paise: math.max(0, o.paise - mine.fold(0, (a, m) => a + m.paise)),
        held: math.max(0, o.held - mine.fold(0, (a, m) => a + m.held)),
        back: math.max(0, o.back - mine.fold(0, (a, m) => a + m.back)),
        moves: o.moves.where((m) => m.gid != gid).toList(),
      );
      if (!next.empty || next.moves.isNotEmpty) out.add(next);
    }
    return out;
  }

  OweMove _move(String what, {int paise = 0, int held = 0, int back = 0}) =>
      OweMove(at: now(), what: what, paise: paise, held: held, back: back);

  Future<void> _write(List<Owe> list) => setSetting(_key, jsonEncode([for (final o in list) o.toJson()]));
}
