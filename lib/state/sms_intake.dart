// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:convert';

import '../data/categories.dart';
import '../data/models.dart';
import '../data/sms_record.dart';
import '../data/sms_senders.dart';
import '../data/store.dart';
import '../logic/sms_parser.dart';
import 'app_state.dart';
import 'banks.dart';
import '../data/split.dart';
import 'splits.dart';

enum SmsOutcomeKind {
  /// Added to the ledger.
  added,

  /// Second leg of a transfer between your own accounts: the first leg was undone.
  self,

  /// Already counted (bank resent it, or the Google Pay / SBI copy of the same payment).
  duplicate,

  /// Looks like a payment, but from a sender Hisaab doesn't trust yet.
  review,

  /// Not a payment (OTP, request, failure, promo...), or the feature is off.
  skipped,
}

/// What one SMS did, with what the popup needs to say about it.
class SmsOutcome {
  const SmsOutcome(
    this.kind, {
    this.entry,
    this.paise = 0,
    this.debit = true,
    this.title = '',
    this.sender = '',
    this.notifyId = 0,
    this.todayLeft,
    this.payback,
    this.person,
    this.todayBudget,
  });

  final SmsOutcomeKind kind;
  final Entry? entry;
  final int paise;
  final bool debit;
  final String title;
  final String sender;

  /// Same number for every SMS about one payment, so the self-transfer update replaces the first popup.
  final int notifyId;

  /// Left to spend today after this SMS; null when no monthly plan is set up.
  final int? todayLeft;

  /// Money in from someone who owes you (known UPI ID, or exactly what one person owes): the popup
  /// asks if they are paying back.
  final PersonBalance? payback;

  /// Today's whole allowance (with [todayLeft], how full today's bar is); null without a plan.
  final int? todayBudget;

  /// Money out to someone you paid for before (same UPI ID / name): the split opens with them picked.
  final Person? person;

  static const skipped = SmsOutcome(SmsOutcomeKind.skipped);
}

/// A past SMS offered in the catch-up list.
class SmsCandidate {
  SmsCandidate({
    required this.address,
    required this.body,
    required this.at,
    required this.txn,
    required this.code,
    this.match,
    this.self = false,
  }) : selected = match == null && !self;

  final String address;
  final String body;
  final DateTime at;
  final SmsTxn txn;
  final String code;

  /// An entry you already typed that looks like this payment (same amount, within a day and a half).
  final Entry? match;

  /// Both legs of a transfer between your own accounts are in the list.
  final bool self;

  bool selected;

  String get title => smsTitle(txn);
}

/// Bank SMS -> ledger. Kept beside [AppState] so the SMS rules live in one place.
extension SmsIntake on AppState {
  static const _onKey = 'sms.on';
  static const _trustedKey = 'sms.trusted';

  bool get smsOn => setting(_onKey) == '1';

  Future<void> setSmsOn(bool on) => setSetting(_onKey, on ? '1' : '0');

  /// Extra sender codes you trusted from the review list (the built-in banks are always trusted).
  List<String> get smsTrusted {
    final raw = setting(_trustedKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      return (jsonDecode(raw) as List).cast<String>();
    } catch (_) {
      return const [];
    }
  }

  bool smsTrustsSender(String code) => knownBankSenders.containsKey(code) || smsTrusted.contains(code);

  Future<void> setSenderTrusted(String code, bool trusted) {
    final next = {...smsTrusted};
    trusted ? next.add(code) : next.remove(code);
    return setSetting(_trustedKey, jsonEncode(next.toList()..sort()));
  }

  /// Handles one SMS. [address] is the sender header ("JK-BOBSMS-S"), [at] when it arrived.
  /// [trust] adds it even from a sender that isn't trusted (approved from the review list).
  Future<SmsOutcome> takeSms(String address, String body, DateTime at, {bool trust = false}) async {
    if (!smsOn) return SmsOutcome.skipped;
    final h = smsHeader(address);
    if (h == null || isPromoOrGov(h.tag)) return SmsOutcome.skipped;
    final t = readBankSms(body).txn;
    if (t == null) return SmsOutcome.skipped;

    final key = smsKey(h.code, body, t);
    final notifyId = smsNotifyId(t.ref ?? key);
    final title = smsTitle(t);
    final known = await store.smsRecords(key: key);
    if (known.isNotEmpty && known.first.status != SmsStatus.review) {
      return SmsOutcome(SmsOutcomeKind.duplicate, paise: t.paise, debit: t.isDebit, title: title, notifyId: notifyId);
    }
    final record = SmsRecord(
      key: key,
      ref: t.ref,
      sender: h.code,
      debit: t.isDebit,
      paise: t.paise,
      at: at,
      status: SmsStatus.review,
      body: body,
      createdAt: now(),
    );

    if (!trust && !smsTrustsSender(h.code)) {
      if (known.isEmpty) await store.saveSms(record);
      return SmsOutcome(
        SmsOutcomeKind.review,
        paise: t.paise,
        debit: t.isDebit,
        title: title,
        sender: h.code,
        notifyId: notifyId,
      );
    }

    // Real money moved in that account, whatever it was for.
    await bankFromSms(
      bank: bankLabel(h.code),
      digits: t.account,
      debit: t.isDebit,
      paise: t.paise,
      balance: t.balance,
      at: at,
    );

    // Sent to one of your own UPI IDs (an account with no SMS on this phone): not spending.
    if (t.isDebit && isOwnUpi(t.party)) {
      await store.saveSms(record.copyWith(status: SmsStatus.self, clearBody: true));
      return SmsOutcome(
        SmsOutcomeKind.self,
        paise: t.paise,
        debit: true,
        title: title,
        sender: h.code,
        notifyId: notifyId,
        todayLeft: _todayLeft(),
      );
    }

    // The other leg of the same payment already came in: money moved between your own accounts.
    if (t.ref != null) {
      final otherLeg = (await store.smsRecords(
        ref: t.ref,
      )).where((r) => r.key != key && r.debit != t.isDebit && r.status != SmsStatus.review);
      if (otherLeg.isNotEmpty) {
        for (final r in otherLeg) {
          if (r.status == SmsStatus.added && r.entryGid != null) {
            final e = entries.where((x) => x.gid == r.entryGid && !x.voided).firstOrNull;
            if (e != null) await setVoid(e, true);
          }
          await store.saveSms(r.copyWith(status: SmsStatus.self, clearBody: true));
        }
        await store.saveSms(record.copyWith(status: SmsStatus.self, clearBody: true));
        return SmsOutcome(
          SmsOutcomeKind.self,
          paise: t.paise,
          debit: t.isDebit,
          title: title,
          sender: h.code,
          notifyId: notifyId,
          todayLeft: _todayLeft(),
        );
      }
    }

    final kind = t.isDebit ? EntryKind.spent : EntryKind.received;
    final saved = await add(
      Entry(
        gid: newGid(),
        kind: kind,
        paise: t.paise,
        title: title,
        category: _categoryFor(title, t, kind),
        method: switch (t.channel) {
          SmsChannel.upi => 'UPI',
          SmsChannel.card => 'Card',
          SmsChannel.bank => 'Bank',
          SmsChannel.giftCard => 'PhonePe',
        },
        at: at,
        note: _note(h.code, t),
        createdAt: now(),
      ),
    );
    await store.saveSms(record.copyWith(status: SmsStatus.added, entryGid: saved.gid, clearBody: true));
    return SmsOutcome(
      SmsOutcomeKind.added,
      entry: saved,
      paise: t.paise,
      debit: t.isDebit,
      title: title,
      sender: h.code,
      notifyId: notifyId,
      todayLeft: _todayLeft(),
      payback: t.isDebit ? null : paybackMatch(t.paise, payee: smsPayee(t)),
      person: t.isDebit ? personForPayee(smsPayee(t)) : null,
      todayBudget: _todayBudget(),
    );
  }

  /// "Not mine" on the popup: undo the entry and remember the SMS as ignored.
  Future<bool> smsNotMine(String gid) async {
    final e = entries.where((x) => x.gid == gid && !x.voided).firstOrNull;
    if (e != null) await setVoid(e, true);
    for (final r in await store.smsRecords(status: SmsStatus.added)) {
      if (r.entryGid == gid) await store.saveSms(r.copyWith(status: SmsStatus.ignored));
    }
    return e != null;
  }

  /// SMS from unknown senders that look like payments, newest first.
  Future<List<SmsRecord>> smsWaiting() => store.smsRecords(status: SmsStatus.review);

  /// Review list: add it (and optionally trust the sender from now on), or ignore it.
  Future<SmsOutcome> smsApprove(SmsRecord r, {required bool trustSender}) async {
    if (trustSender) await setSenderTrusted(r.sender, true);
    return takeSms(r.sender, r.body ?? '', r.at, trust: true);
  }

  Future<void> smsIgnore(SmsRecord r) => store.saveSms(r.copyWith(status: SmsStatus.ignored, clearBody: true));

  /// Past bank SMS ([inbox] = sender, text, time) that aren't in Hisaab yet, newest first.
  /// Payments you already typed in are found and left unticked, like transfers between your own accounts.
  Future<List<SmsCandidate>> smsCatchUp(List<({String address, String body, DateTime at})> inbox) async {
    final out = <SmsCandidate>[];
    final seenKeys = <String>{};
    final legs = <String, Set<bool>>{};
    final parsed = <({String address, String body, DateTime at, SmsTxn t, String code, String key})>[];
    for (final m in inbox) {
      final h = smsHeader(m.address);
      if (h == null || isPromoOrGov(h.tag) || !smsTrustsSender(h.code)) continue;
      final t = readBankSms(m.body).txn;
      if (t == null) continue;
      final key = smsKey(h.code, m.body, t);
      if (!seenKeys.add(key)) continue; // resent / SBI copy inside the list itself
      if ((await store.smsRecords(key: key)).isNotEmpty) continue; // already handled
      if (t.ref != null) (legs[t.ref!] ??= {}).add(t.isDebit);
      parsed.add((address: m.address, body: m.body, at: m.at, t: t, code: h.code, key: key));
    }
    final fromSms = {for (final r in await store.smsRecords()) ?r.entryGid};
    for (final p in parsed) {
      final self = p.t.ref != null && legs[p.t.ref!]!.length == 2;
      final kind = p.t.isDebit ? EntryKind.spent : EntryKind.received;
      final match = self
          ? null
          : entries
                .where(
                  (e) =>
                      !e.voided &&
                      e.kind == kind &&
                      e.paise == p.t.paise &&
                      !fromSms.contains(e.gid) &&
                      e.at.difference(p.at).inHours.abs() <= 36,
                )
                .firstOrNull;
      out.add(
        SmsCandidate(address: p.address, body: p.body, at: p.at, txn: p.t, code: p.code, match: match, self: self),
      );
    }
    out.sort((a, b) => b.at.compareTo(a.at));
    return out;
  }

  /// Adds the ticked catch-up rows, oldest first, through the same rules as a new SMS.
  Future<int> smsAddPicked(List<SmsCandidate> rows) async {
    var n = 0;
    for (final c in rows.where((r) => r.selected).toList()..sort((a, b) => a.at.compareTo(b.at))) {
      if ((await takeSms(c.address, c.body, c.at)).kind == SmsOutcomeKind.added) n++;
    }
    return n;
  }

  int? _todayBudget() {
    final pic = picture(currentPeriod);
    return pic.moneyIn <= 0 ? null : pic.todayAllowance;
  }

  int? _todayLeft() {
    final pic = picture(currentPeriod);
    if (pic.moneyIn <= 0) return null; // no plan / income yet: there is no daily budget to show
    return pic.todayLeft;
  }

  String _categoryFor(String title, SmsTxn t, EntryKind kind) {
    if (title == 'Bank charges') return 'Bills';
    if (kind == EntryKind.received && t.refund) return 'Refund';
    final generic = title == 'UPI payment' || title == 'Bank payment' || title == 'Money received';
    return (generic ? null : suggestCategory(title, kind)) ?? defaultCategory(kind);
  }

  String _note(String code, SmsTxn t) => [
    'From ${bankLabel(code)} SMS${t.account == null ? '' : ' ··${t.account}'}',
    if (t.party != null && t.party!.contains('@')) t.party!,
    if (t.ref != null) 'Ref ${t.ref}',
  ].join(' · ');
}

/// How the other side of an SMS payment is remembered (same as [payeeOf] for its entry).
String? smsPayee(SmsTxn t) {
  final p = t.party;
  if (p != null && p.contains('@')) return p.toLowerCase();
  return payeeName(smsTitle(t));
}

/// One key per SMS meaning. With a reference number, every SMS about the same payment in the same
/// direction shares it (resends, the Google Pay / SBI copy); without one, the exact text is the key.
String smsKey(String code, String body, SmsTxn t) {
  if (t.ref != null) return '${t.ref}|${t.isDebit ? 'debit' : 'credit'}';
  return 'h:${_fnv('$code|${body.replaceAll(RegExp(r'\s+'), ' ').trim()}')}';
}

/// Stable notification id (positive 31-bit) for a payment.
int smsNotifyId(String source) => int.parse(_fnv(source).substring(0, 7), radix: 16);

/// FNV-1a 64-bit as hex: stable across app versions, unlike String.hashCode.
String _fnv(String s) {
  var h = BigInt.parse('cbf29ce484222325', radix: 16);
  final prime = BigInt.parse('100000001b3', radix: 16);
  final mask = (BigInt.one << 64) - BigInt.one;
  for (final b in utf8.encode(s)) {
    h = ((h ^ BigInt.from(b)) * prime) & mask;
  }
  return h.toRadixString(16).padLeft(16, '0');
}
