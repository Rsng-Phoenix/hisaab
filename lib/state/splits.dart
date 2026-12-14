// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:convert';
import 'dart:math' as math;

import '../data/models.dart';
import '../data/owe.dart';
import '../data/split.dart';
import '../data/store.dart';
import '../logic/split_math.dart';
import '../logic/split_reader.dart';
import 'app_state.dart';
import 'banks.dart';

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

/// You and one person, across every group and outside them.
class PersonBalance {
  const PersonBalance({
    required this.person,
    required this.owesYou,
    required this.youOwe,
    required this.kept,
    required this.borrowed,
    required this.counted,
    required this.last,
  });

  final Person person;

  /// They owe you (bills you paid for them, money you lent).
  final int owesYou;

  /// You owe them, in total (bills they paid for you + [kept] + [borrowed]).
  final int youOwe;

  /// Part of [youOwe] that is their money you keep for them.
  final int kept;

  /// Part of [youOwe] that you borrowed and will return.
  final int borrowed;

  /// Part of [owesYou] that counted in full as your spending; paid back, it comes back to your month.
  final int counted;

  /// Last time anything changed between you.
  final DateTime last;

  String get id => person.id;
  String get name => person.name;

  /// Part of [youOwe] for bills they paid for you.
  int get forBills => youOwe - kept - borrowed;

  /// Their money with you in total (kept + borrowed).
  int get theirs => kept + borrowed;

  bool get settled => owesYou == 0 && youOwe == 0;
}

/// A group's history from an import file ("split" section), read but not applied yet. Names are as
/// the split app shows them; "You" is you.
class SplitImport {
  SplitImport(Map<String, dynamic> raw)
    : group = Map<String, dynamic>.from(raw['group'] as Map),
      bills = [for (final x in (raw['bills'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)],
      pays = [for (final x in (raw['pays'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];

  final Map<String, dynamic> group;
  final List<Map<String, dynamic>> bills, pays;

  static const you = 'You';

  String get name => group['name'] as String;

  /// Everyone in the file except you, in the group's order.
  List<String> get names {
    final out = <String>{...(group['members'] as List).cast<String>()};
    for (final b in bills) {
      out
        ..add(b['payer'] as String)
        ..addAll((b['shares'] as Map).keys.cast<String>());
    }
    for (final p in pays) {
      out
        ..add(p['frm'] as String)
        ..add(p['to'] as String);
    }
    return out.where((n) => n != you).toList();
  }

  /// The file's items as bills and payments, with each name turned into a person id by [id].
  (List<Bill>, List<Pay>) build(String Function(String name) id, DateTime now) {
    String who(String n) => n == you ? me : id(n);
    DateTime at(Object? v) => v is String ? (DateTime.tryParse(v) ?? now) : now;
    final g = group['id'] as String;
    return (
      [
        for (final b in bills)
          Bill(
            id: b['id'] as String,
            group: g,
            at: at(b['at']),
            title: b['title'] as String,
            paise: b['paise'] as int,
            payer: who(b['payer'] as String),
            shares: {for (final e in (b['shares'] as Map).entries) who(e.key as String): e.value as int},
            deleted: b['deleted'] == true,
            note: (b['note'] as String?) ?? '',
          ),
      ],
      [
        for (final p in pays)
          Pay(
            id: p['id'] as String,
            group: g,
            at: at(p['at']),
            from: who(p['frm'] as String),
            to: who(p['to'] as String),
            paise: p['paise'] as int,
            via: PayVia.values.firstWhere((v) => v.name == p['via'], orElse: () => PayVia.marked),
            note: (p['note'] as String?) ?? '',
          ),
      ],
    );
  }

  /// What each person owes you (> 0) or you owe them (< 0) in this group once imported.
  Map<String, int> withYou() {
    final (b, p) = build((n) => n, DateTime(2000));
    final bal = Balances(b, p);
    return {for (final n in names) n: bal.of(n, me)};
  }
}

/// The split book: people, groups, bills and payments, kept as one setting. Your ledger entries
/// carry the part that was not yours ([Entry.others]), so a shared bill counts only your share and
/// a payback is not income.
extension Splits on AppState {
  static const key = 'split';

  /// Before 14 Dec 2026 the Owes me tab kept its own list here; it is read once and left as it was.
  static const oldKey = 'owes';

  SplitBook get book {
    final raw = setting(key);
    if (raw == null || raw.isEmpty) return SplitBook.empty;
    final hit = _cache[this];
    if (hit != null && identical(hit.$1, raw)) return hit.$2;
    try {
      final b = SplitBook.fromJson(Map<String, Object?>.from(jsonDecode(raw) as Map));
      _cache[this] = (raw, b);
      return b;
    } catch (_) {
      return SplitBook.empty;
    }
  }

  Future<void> _save(SplitBook b) => setSetting(key, jsonEncode(b.toJson()));

  // ---------------------------------------------------------------- people & groups

  List<Person> get people => [...book.people]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  Person? personById(String id) => book.people.where((p) => p.id == id).firstOrNull;

  /// Same name (any case); else the same first name when only one person has it.
  Person? personNamed(String name) {
    final key = name.trim().toLowerCase();
    if (key.isEmpty) return null;
    final exact = book.people.where((p) => p.name.toLowerCase() == key).firstOrNull;
    if (exact != null) return exact;
    String first(String n) => n.trim().split(RegExp(r'\s+')).first.toLowerCase();
    final hits = book.people.where((p) => first(p.name) == first(key)).toList();
    return hits.length == 1 ? hits.single : null;
  }

  /// "You" for [me], else the person's name.
  String nameOf(String id) => id == me ? 'You' : (personById(id)?.name ?? 'Someone');

  /// The person whose payments look like [payee] in SMS (learned from earlier payments).
  Person? personForPayee(String? payee) {
    if (payee == null) return null;
    return book.people.where((p) => p.payees.contains(payee)).firstOrNull;
  }

  /// The person named [name], added when new.
  Future<Person> ensurePerson(String name) async {
    final found = book.people.where((p) => p.name.toLowerCase() == name.trim().toLowerCase()).firstOrNull;
    if (found != null) return found;
    final p = Person(id: newGid(), name: name.trim(), at: now());
    await _save(book.copyWith(people: [...book.people, p]));
    return p;
  }

  Future<void> renamePerson(String id, String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    await _save(book.copyWith(people: [for (final p in book.people) p.id == id ? p.copyWith(name: clean) : p]));
  }

  List<Group> get groups => [...book.groups]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  Group? groupById(String? id) => id == null ? null : book.groups.where((g) => g.id == id).firstOrNull;

  /// New group, or changes to one. [members] are person ids; you are always in.
  Future<Group> saveGroup({String? id, required String name, required List<String> members}) async {
    final m = [me, ...members.where((x) => x != me)];
    final old = groupById(id);
    final g = old?.copyWith(name: name.trim(), members: m) ?? Group(id: newGid(), name: name.trim(), members: m, at: now());
    await _save(book.copyWith(groups: [...book.groups.where((x) => x.id != g.id), g]));
    return g;
  }

  // ---------------------------------------------------------------- reading balances

  /// Balances inside one group, or across everything when [group] is null.
  Balances balances({String? group}) => Balances(
    group == null ? book.liveBills : book.liveBills.where((b) => b.group == group),
    group == null ? book.livePays : book.livePays.where((p) => p.group == group),
  );

  /// You and [personId], across everything.
  PersonBalance balanceWith(String personId) => _replay(book, personId);

  /// Everyone you have something open with, biggest first.
  List<PersonBalance> get personBalances {
    final b = book;
    return [for (final p in b.people) _replay(b, p.id)]
      ..sort((x, y) => (y.owesYou + y.youOwe).compareTo(x.owesYou + x.youOwe));
  }

  /// Everyone together: what they owe you.
  int get owedTotal => personBalances.fold(0, (a, x) => a + x.owesYou);

  /// Everyone together: what you owe (bills, their money, loans).
  int get youOweTotal => personBalances.fold(0, (a, x) => a + x.youOwe);

  /// Your money if everyone settled today and every bill already set aside for was paid:
  /// bank + what comes back − what you owe (bills, their money, loans) − money set aside for bills.
  int get freeAfterEverything => bankTotal + owedTotal - youOweTotal - earmarked;

  /// Everyone together: their money in your account (kept + borrowed).
  int get theirsTotal => personBalances.fold(0, (a, x) => a + x.theirs);

  /// Walks every bill and payment between you and [id] in time order, keeping what you owe apart
  /// by kind (their bills, borrowed, kept) and what they owe you apart by whether it counted as
  /// your spending. Money one way always clears the other way first, so only one side is ever open.
  /// Totals always equal the plain pair balance.
  PersonBalance _replay(SplitBook b, String id) {
    final person = b.people.firstWhere((p) => p.id == id);
    var bills = 0, borrowed = 0, kept = 0; // you owe them
    var counted = 0, other = 0; // they owe you
    var last = person.at;

    /// You owe them less by [v]: their bills first, then borrowed, then kept; beyond that they owe you.
    void youOweLess(int v, {bool money = false, bool countedSide = false}) {
      for (final take in money ? [1, 2, 0] : [0, 1, 2]) {
        final have = [bills, borrowed, kept][take];
        final off = math.min(have, v);
        v -= off;
        if (take == 0) bills -= off;
        if (take == 1) borrowed -= off;
        if (take == 2) kept -= off;
      }
      if (countedSide) {
        counted += v;
      } else {
        other += v;
      }
    }

    /// They owe you less by [v]: the counted part first ([fromCounted] of it when a payback already
    /// recorded how much went back to your month), then the rest; beyond that you owe them.
    void theyOweLess(int v, {int? fromCounted, required void Function(int) rest}) {
      final c = math.min(counted, fromCounted ?? v);
      counted -= c;
      v -= c;
      final o = math.min(other, v);
      other -= o;
      v -= o;
      final c2 = math.min(counted, v);
      counted -= c2;
      v -= c2;
      if (v > 0) rest(v);
    }

    final events = <(DateTime, int, Object)>[
      for (final (i, x) in b.bills.indexed)
        if (!x.deleted && (x.payer == id || x.payer == me) && (x.shares.containsKey(id) || x.shares.containsKey(me)))
          (x.at, i, x),
      for (final (i, x) in b.pays.indexed)
        if (!x.deleted && ((x.from == id && x.to == me) || (x.from == me && x.to == id))) (x.at, 100000 + i, x),
    ]..sort((p, q) => p.$1 != q.$1 ? p.$1.compareTo(q.$1) : p.$2.compareTo(q.$2));

    for (final (at, _, x) in events) {
      if (at.isAfter(last)) last = at;
      if (x is Bill) {
        if (x.payer == me) {
          youOweLess(x.shareOf(id), countedSide: x.counted);
        } else if (x.payer == id) {
          theyOweLess(x.shareOf(me), rest: (v) => bills += v);
        }
        continue;
      }
      final p = x as Pay;
      if (p.from == id) {
        switch (p.kind) {
          case PayKind.settle:
          case PayKind.giveBack:
            theyOweLess(p.paise, fromCounted: p.entry == null ? null : p.refund, rest: (v) => kept += v);
          case PayKind.keep:
            kept += p.paise;
          case PayKind.loan:
            borrowed += p.paise;
        }
      } else {
        // From you to them: settling bills, giving their money back, or a loan.
        switch (p.kind) {
          case PayKind.settle:
            youOweLess(p.paise);
          case PayKind.giveBack:
            youOweLess(p.paise, money: true);
          case PayKind.keep:
          case PayKind.loan:
            youOweLess(p.paise, money: true);
        }
      }
    }
    return PersonBalance(
      person: person,
      owesYou: counted + other,
      youOwe: bills + borrowed + kept,
      kept: kept,
      borrowed: borrowed,
      counted: counted,
      last: last,
    );
  }

  /// Bills and payments between you and [personId] (what makes up [balanceWith]), newest first.
  List<Object> historyWith(String personId) => _newestFirst(
    book.bills.where(
      (b) =>
          (b.payer == me && b.shares.containsKey(personId)) || (b.payer == personId && b.shares.containsKey(me)),
    ),
    book.pays.where((p) => (p.from == personId && p.to == me) || (p.from == me && p.to == personId)),
  );

  /// Bills and payments in a group, newest first (deleted ones too, shown struck through).
  List<Object> historyOf(String groupId) => _newestFirst(
    book.bills.where((b) => b.group == groupId),
    book.pays.where((p) => p.group == groupId),
  );

  static List<Object> _newestFirst(Iterable<Bill> bills, Iterable<Pay> pays) {
    DateTime at(Object x) => x is Bill ? x.at : (x as Pay).at;
    return <Object>[...bills, ...pays]..sort((a, b) => at(b).compareTo(at(a)));
  }

  // ---------------------------------------------------------------- writing

  /// Adds a bill, or replaces the one with the same id. When you paid it from your bank ([Bill.entry]),
  /// that payment counts only your share.
  Future<Bill> saveBill(Bill b) async {
    final cur = book;
    final linked = b.entry == null
        ? cur
        : cur.copyWith(
            // One bill per payment: splitting the same payment again replaces the old split.
            bills: [for (final x in cur.bills) x.entry == b.entry && x.id != b.id ? x.copyWith(deleted: true) : x],
            pays: [for (final x in cur.pays) x.entry == b.entry ? x.copyWith(deleted: true) : x],
          );
    await _save(linked.copyWith(bills: [...linked.bills.where((x) => x.id != b.id), b]));
    await _syncEntry(b.entry);
    return b;
  }

  Future<void> deleteBill(String id) async {
    final b = book.bills.where((x) => x.id == id).firstOrNull;
    if (b == null) return;
    await _save(book.copyWith(bills: [for (final x in book.bills) x.id == id ? x.copyWith(deleted: true) : x]));
    await _syncEntry(b.entry);
  }

  /// Puts a deleted bill back (Undo).
  Future<void> restoreBill(String id) async {
    final b = book.bills.where((x) => x.id == id).firstOrNull;
    if (b == null) return;
    await _save(book.copyWith(bills: [for (final x in book.bills) x.id == id ? x.copyWith(deleted: false) : x]));
    await _syncEntry(b.entry);
  }

  /// Adds a payment, or replaces the one with the same id. Money that came in or went out through
  /// your bank ([Pay.entry]) is marked on that entry: a payback is not income (except money you had
  /// counted as your own spending), returning someone's money is not spending.
  Future<Pay> savePay(Pay p) async {
    final cur = book;
    final base = cur.copyWith(
      bills: [for (final x in cur.bills) p.entry != null && x.entry == p.entry ? x.copyWith(deleted: true) : x],
      pays: [
        for (final x in cur.pays)
          if (x.id != p.id) p.entry != null && x.entry == p.entry ? x.copyWith(deleted: true) : x,
      ],
    );
    var saved = p;
    if (p.to == me && p.kind == PayKind.settle && p.from != me) {
      // Paid back: the part of what they owe that had counted as your spending returns to your month.
      final before = _replay(base, p.from);
      saved = p.copyWith(refund: p.entry == null ? 0 : math.min(p.paise, before.counted));
    }
    await _save(base.copyWith(pays: [...base.pays, saved]));
    await _syncEntry(p.entry);
    return saved;
  }

  Future<void> deletePay(String id) async {
    final p = book.pays.where((x) => x.id == id).firstOrNull;
    if (p == null) return;
    await _save(book.copyWith(pays: [for (final x in book.pays) x.id == id ? x.copyWith(deleted: true) : x]));
    await _syncEntry(p.entry);
  }

  Future<void> restorePay(String id) async {
    final p = book.pays.where((x) => x.id == id).firstOrNull;
    if (p == null) return;
    await _save(book.copyWith(pays: [for (final x in book.pays) x.id == id ? x.copyWith(deleted: false) : x]));
    await _syncEntry(p.entry);
  }

  /// Sets [Entry.others] on the ledger entry [gid] from whatever is linked to it now.
  Future<void> _syncEntry(String? gid) async {
    if (gid == null) return;
    final e = byGid(gid);
    if (e == null) return;
    final others = _othersFor(gid, e);
    if (others != e.others) await revise(e.copyWith(others: others));
  }

  int _othersFor(String gid, Entry e) {
    final b = book.liveBills.where((x) => x.entry == gid).firstOrNull;
    if (b != null) return (b.payer == me ? b.paise - b.shareOf(me) : 0).clamp(0, e.paise);
    final p = book.livePays.where((x) => x.entry == gid).firstOrNull;
    if (p == null) return 0;
    if (p.to == me) return (p.paise - p.refund).clamp(0, e.paise); // paid back / kept / lent to you
    if (p.from == me) {
      // Settling up counts as your spending (your share of their bills); more than you owed is a loan.
      if (p.kind != PayKind.settle) return p.paise.clamp(0, e.paise);
      final others = book.copyWith(pays: book.pays.where((x) => x.id != p.id).toList());
      final owed = math.max(Balances(others.liveBills, others.livePays).of(me, p.to), 0);
      return math.max(0, p.paise - owed).clamp(0, e.paise);
    }
    return 0;
  }

  // ---------------------------------------------------------------- one payment for / from someone

  /// Who [gid] was for / from, with each person's part (for the entry view).
  List<({String name, int paise, String what})> othersOf(String gid) {
    final out = <({String name, int paise, String what})>[];
    for (final b in book.liveBills.where((x) => x.entry == gid)) {
      b.shares.forEach((who, paise) {
        if (who != me && who != b.payer) out.add((name: nameOf(who), paise: paise, what: 'their share'));
      });
    }
    for (final p in book.livePays.where((x) => x.entry == gid)) {
      final who = p.from == me ? p.to : p.from;
      out.add((name: nameOf(who), paise: p.paise, what: p.kind.label.toLowerCase()));
    }
    return out;
  }

  /// "All mine": takes [e] back out of every bill and payment.
  Future<Entry> clearOthers(Entry e) async {
    await dropOthersOf(e.gid);
    return byGid(e.gid) ?? e;
  }

  /// Marks everything linked to entry [gid] deleted (when the entry is voided or made "all mine").
  Future<void> dropOthersOf(String gid) async {
    final cur = book;
    if (!cur.liveBills.any((b) => b.entry == gid) && !cur.livePays.any((p) => p.entry == gid)) return;
    await _save(
      cur.copyWith(
        bills: [for (final x in cur.bills) x.entry == gid ? x.copyWith(deleted: true) : x],
        pays: [for (final x in cur.pays) x.entry == gid ? x.copyWith(deleted: true) : x],
      ),
    );
    await _syncEntry(gid);
  }

  /// You paid [e] partly or wholly for others: [shares] is name -> their part; the rest is yours.
  Future<Entry> payFor(Entry e, Map<String, int> shares, {String? group}) async {
    final s = <String, int>{};
    for (final x in shares.entries) {
      if (x.key.trim().isEmpty || x.value <= 0) continue;
      s[(await ensurePerson(x.key)).id] = x.value;
    }
    final theirs = s.values.fold(0, (a, v) => a + v);
    if (theirs < e.paise) s[me] = e.paise - theirs;
    final total = math.max(theirs, e.paise);
    await saveBill(
      Bill(id: newGid(), group: group, at: e.at, title: e.title, paise: total, payer: me, shares: s, entry: e.gid),
    );
    if (shares.length == 1) await learnPayee(shares.keys.single, payeeOf(e));
    return byGid(e.gid) ?? e;
  }

  /// Money in [e] came from [name] ([paise] of it).
  Future<Entry> takeFrom(Entry e, String name, int paise, OweIn how) async {
    final who = await ensurePerson(name);
    await savePay(
      Pay(
        id: newGid(),
        at: e.at,
        from: who.id,
        to: me,
        paise: paise,
        kind: switch (how) {
          OweIn.back => PayKind.settle,
          OweIn.keep => PayKind.keep,
          OweIn.borrow => PayKind.loan,
        },
        entry: e.gid,
        group: _groupOwing(who.id),
      ),
    );
    await learnPayee(name, payeeOf(e));
    return byGid(e.gid) ?? e;
  }

  /// The group where [personId] owes you the most (paybacks settle there), if any.
  String? _groupOwing(String personId) {
    String? best;
    var most = 0;
    for (final g in book.groups.where((g) => g.members.contains(personId))) {
      final v = balances(group: g.id).of(personId, me);
      if (v > most) {
        most = v;
        best = g.id;
      }
    }
    return best;
  }

  /// How much of [paise] paid back by [name] goes back into your month.
  int paybackRefund(String name, int paise) {
    final p = personNamed(name);
    if (p == null) return 0;
    return math.min(paise, balanceWith(p.id).counted);
  }

  /// The person most likely paying back: the one this payer is known to be, or else the only
  /// person who owes exactly [paise].
  PersonBalance? paybackMatch(int paise, {String? payee}) {
    final known = personForPayee(payee);
    if (known != null) return balanceWith(known.id);
    final hits = personBalances.where((b) => b.owesYou == paise).toList();
    return hits.length == 1 ? hits.single : null;
  }

  /// Remembers that payments to / from [payee] are [name]'s. A UPI ID belongs to one person only.
  Future<void> learnPayee(String name, String? payee) async {
    if (payee == null) return;
    final who = personNamed(name);
    if (who == null) return;
    await _save(
      book.copyWith(
        people: [
          for (final p in book.people)
            p.id == who.id
                ? (p.payees.contains(payee) ? p : p.copyWith(payees: [...p.payees, payee]))
                : (p.payees.contains(payee) ? p.copyWith(payees: p.payees.where((x) => x != payee).toList()) : p),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- by hand

  /// Sets what [personId] owes you / you owe them (outside any group) by adding one change, so
  /// history shows it. [owesYou] > 0 and [youOwe] > 0 can't both be true; the bigger one wins.
  Future<void> setBalance(String personId, {required int owesYou, required int youOwe, String what = 'Changed by hand'}) async {
    final target = owesYou - youOwe; // > 0: they owe you
    final cur = balanceWith(personId);
    final diff = target - (cur.owesYou - cur.youOwe);
    if (diff == 0) return;
    if (diff > 0) {
      await saveBill(
        Bill(id: newGid(), at: now(), title: what, paise: diff, payer: me, shares: {personId: diff}, counted: true),
      );
    } else {
      // A bill they paid for you: what you owe them goes up (or what they owe you goes down).
      await saveBill(Bill(id: newGid(), at: now(), title: what, paise: -diff, payer: personId, shares: {me: -diff}));
    }
  }

  /// "Paid back" on Owes me: what they owe you goes to zero. Returns the payment, for Undo.
  Future<Pay?> settleWith(String personId) async {
    final b = balanceWith(personId);
    if (b.owesYou <= 0) return null;
    return savePay(
      Pay(id: newGid(), at: now(), from: personId, to: me, paise: b.owesYou, via: PayVia.marked, note: 'Paid back'),
    );
  }

  // ---------------------------------------------------------------- screenshots from split apps

  /// What [found] would change, person by person (shown before applying).
  List<({SplitBalance found, PersonBalance? person})> splitPreview(List<SplitBalance> found) => [
    for (final f in found)
      (found: f, person: personNamed(f.name) == null ? null : balanceWith(personNamed(f.name)!.id)),
  ];

  /// Sets each person's balance with you to what the split app says. Money they gave you to keep is
  /// not in split apps, so it stays on top. Same screenshots again change nothing.
  Future<int> applySplit(List<SplitBalance> found, {String source = 'split app'}) async {
    var changed = 0;
    for (final f in found) {
      final p = personNamed(f.name) ?? await ensurePerson(f.name);
      final b = balanceWith(p.id);
      final owesYou = f.theyOweYou ? f.paise : 0;
      final youOwe = (f.theyOweYou ? 0 : f.paise) + b.kept;
      if (b.owesYou == owesYou && b.youOwe == youOwe) continue;
      await setBalance(p.id, owesYou: owesYou, youOwe: youOwe, what: 'From $source');
      changed++;
    }
    return changed;
  }

  // ---------------------------------------------------------------- a group's history from a file

  /// Who [name] most likely is among your people: same name, same first name, or a first name one
  /// letter apart ("Vikas" / "Vikash"), when only one person fits.
  Person? guessPerson(String name) {
    final exact = personNamed(name);
    if (exact != null) return exact;
    String first(String n) => n.trim().split(RegExp(r'\s+')).first.toLowerCase();
    final f = first(name);
    final hits = book.people.where((p) => _oneApart(first(p.name), f)).toList();
    return hits.length == 1 ? hits.single : null;
  }

  static bool _oneApart(String a, String b) {
    if (a == b) return true;
    if ((a.length - b.length).abs() > 1) return false;
    var i = 0, j = 0, edits = 0;
    while (i < a.length && j < b.length) {
      if (a[i] == b[j]) {
        i++;
        j++;
        continue;
      }
      if (++edits > 1) return false;
      if (a.length > b.length) {
        i++;
      } else if (b.length > a.length) {
        j++;
      } else {
        i++;
        j++;
      }
    }
    return edits + (a.length - i) + (b.length - j) <= 1;
  }

  /// Adds [x] as a group. [ids]: file name -> one of your people's ids, or null for a new person.
  /// Only adds: bills and payments already in the book (same id) are skipped. When someone already
  /// had the exact same amount with you outside any group (noted by hand or from a screenshot), that
  /// was this group's money: it is moved into the group so it is not counted twice. Returns a summary.
  Future<String> importSplit(SplitImport x, Map<String, String?> ids) async {
    final resolved = <String, String>{};
    for (final n in x.names) {
      resolved[n] = ids[n] ?? (await ensurePerson(n)).id;
    }
    final gid = x.group['id'] as String;
    // What each person has with you outside this group (the group may already be partly imported).
    final inGroup = balances(group: gid);
    final outsideBefore = {
      for (final id in resolved.values) id: balanceWith(id).owesYou - balanceWith(id).youOwe - inGroup.of(id, me),
    };
    final cur = book;
    final (bills, pays) = x.build((n) => resolved[n]!, now());
    final haveB = {for (final b in cur.bills) b.id}, haveP = {for (final p in cur.pays) p.id};
    final newB = bills.where((b) => !haveB.contains(b.id)).toList();
    final newP = pays.where((p) => !haveP.contains(p.id)).toList();
    final group = groupById(gid) ?? Group(id: gid, name: x.name, members: [me, ...resolved.values], at: now());
    // Bills you paid in the split app came out of your own money: paid back, they return to your month.
    final counted = [for (final b in newB) b.payer == me ? b.copyWith(counted: true) : b];
    await _save(
      cur.copyWith(
        groups: [...cur.groups.where((g) => g.id != gid), group],
        bills: [...cur.bills, ...counted],
        pays: [...cur.pays, ...newP],
      ),
    );
    final g = balances(group: gid);
    final moved = <String>[], apart = <String>[];
    for (final e in resolved.entries) {
      final outside = outsideBefore[e.value]!;
      if (outside == 0) continue;
      if (outside == g.of(e.value, me)) {
        final title = 'Moved into ${x.name}';
        await saveBill(
          outside > 0
              ? Bill(id: newGid(), at: now(), title: title, paise: outside, payer: e.value, shares: {me: outside})
              : Bill(id: newGid(), at: now(), title: title, paise: -outside, payer: me, shares: {e.value: -outside}),
        );
        moved.add(e.key);
      } else {
        apart.add(e.key);
      }
    }
    return [
      'Added ${newB.length} bills and ${newP.length} payments to ${x.name}',
      if (moved.isNotEmpty) '${moved.join(', ')}: same amount as before, now inside the group',
      if (apart.isNotEmpty) '${apart.join(', ')}: amounts outside the group kept as they were',
    ].join('. ');
  }

  // ---------------------------------------------------------------- moving the old Owes me list in

  /// Reads the old Owes me list into the split book once (14 Dec 2026). The old setting is kept as
  /// it was. Every change keeps its link to the payment it came from, and each person ends with
  /// exactly the amounts the old list showed.
  Future<void> migrateOwes() async {
    if (setting(key) != null) return;
    final raw = setting(oldKey);
    if (raw == null || raw.isEmpty) return;
    final List<Owe> old;
    try {
      old = [for (final x in jsonDecode(raw) as List) Owe.fromJson(Map<String, Object?>.from(x as Map))];
    } catch (_) {
      return;
    }
    final people = <Person>[];
    final bills = <Bill>[];
    final pays = <Pay>[];
    for (final o in old) {
      final id = o.id;
      people.add(Person(id: id, name: o.name, at: o.at, payees: o.payees));
      for (final m in o.moves) {
        final out = -m.held - m.back; // their money used up paying for them
        if (m.gid != null && (m.paise > 0 || out > 0)) {
          final part = math.max<int>(m.paise, 0) + math.max<int>(out, 0);
          bills.add(Bill(id: newGid(), at: m.at, title: m.what, paise: part, payer: me, shares: {id: part}, entry: m.gid));
          continue;
        }
        if (m.paise > 0) {
          bills.add(Bill(id: newGid(), at: m.at, title: m.what, paise: m.paise, payer: me, shares: {id: m.paise}, counted: true));
        }
        if (m.paise < 0) {
          pays.add(
            Pay(
              id: newGid(),
              at: m.at,
              from: id,
              to: me,
              paise: -m.paise + math.max(m.held, 0),
              entry: m.gid,
              refund: m.refund,
              via: m.gid == null ? PayVia.marked : PayVia.upi,
              note: m.what,
            ),
          );
          continue;
        }
        if (m.back > 0 && m.gid == null) {
          // Noted by hand or read from a split app: bills they paid for you.
          bills.add(Bill(id: newGid(), at: m.at, title: m.what, paise: m.back, payer: id, shares: {me: m.back}));
        }
        for (final (v, kind) in [(m.held, PayKind.keep), (m.back > 0 && m.gid == null ? 0 : m.back, PayKind.loan)]) {
          if (v > 0) {
            pays.add(Pay(id: newGid(), at: m.at, from: id, to: me, paise: v, kind: kind, entry: m.gid, via: m.gid == null ? PayVia.marked : PayVia.upi, note: m.what));
          } else if (v < 0) {
            pays.add(Pay(id: newGid(), at: m.at, from: me, to: id, paise: -v, kind: PayKind.giveBack, via: PayVia.marked, note: m.what));
          }
        }
      }
    }
    var b = SplitBook(people: people, bills: bills, pays: pays);
    // The old list never let an amount go below zero, so a replay can drift. Anyone who doesn't come
    // out exactly as the old list showed starts from those amounts instead (links to payments dropped).
    final at = now();
    for (final o in old) {
      final got = _replay(b, o.id);
      if (got.owesYou == o.paise && got.youOwe == o.held + o.back && got.kept == o.held && got.counted == o.counted) continue;
      bool mine(String? x) => x == o.id;
      b = b.copyWith(
        bills: [
          ...b.bills.where((x) => !x.shares.containsKey(o.id) && !mine(x.payer)),
          if (o.counted > 0)
            Bill(id: newGid(), at: at, title: 'Carried over', paise: o.counted, payer: me, shares: {o.id: o.counted}, counted: true),
          if (o.paise > o.counted)
            Bill(id: newGid(), at: at, title: 'Carried over', paise: o.paise - o.counted, payer: me, shares: {o.id: o.paise - o.counted}),
          if (o.back > 0) Bill(id: newGid(), at: at, title: 'Carried over', paise: o.back, payer: o.id, shares: {me: o.back}),
        ],
        pays: [
          ...b.pays.where((x) => !mine(x.from) && !mine(x.to)),
          if (o.held > 0) Pay(id: newGid(), at: at, from: o.id, to: me, paise: o.held, kind: PayKind.keep, via: PayVia.marked, note: 'Carried over'),
        ],
      );
    }
    await _save(b);
  }
}

/// Parsed book per state, so the setting is decoded once per change, not on every read.
final _cache = Expando<(String, SplitBook)>('splitBook');
