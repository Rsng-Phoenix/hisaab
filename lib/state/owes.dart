// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:convert';
import 'dart:math' as math;

import '../data/models.dart';
import '../data/money.dart';
import '../data/owe.dart';
import '../data/store.dart';
import 'app_state.dart';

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
        .apply(_move('Changed by hand', paise: paise - before.paise, held: held - before.held, back: back - before.back))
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
    await _write(list);
    return revise(e.copyWith(others: math.min(total, e.paise)));
  }

  /// Money in [e] came from [name] ([paise] of it): paying back, their money to keep, or a loan.
  /// That part is not your income.
  Future<Entry> takeFrom(Entry e, String name, int paise, OweIn how) async {
    final list = _withoutGid([...owes], e.gid);
    final i = _indexFor(list, name.trim());
    final o = list[i];
    final OweMove m;
    switch (how) {
      case OweIn.back:
        final off = math.min(o.paise, paise);
        m = OweMove(at: e.at, what: 'Paid back · ${e.title}', gid: e.gid, paise: -off, held: paise - off);
      case OweIn.keep:
        m = OweMove(at: e.at, what: 'Their money to keep', gid: e.gid, held: paise);
      case OweIn.borrow:
        m = OweMove(at: e.at, what: 'Borrowed', gid: e.gid, back: paise);
    }
    list[i] = o.apply(m);
    await _write(list);
    return revise(e.copyWith(others: math.min(paise, e.paise)));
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

  /// The person most likely paying back [paise]: exactly what one person owes.
  Owe? paybackMatch(int paise) {
    final hits = owes.where((o) => o.paise == paise).toList();
    return hits.length == 1 ? hits.single : null;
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
