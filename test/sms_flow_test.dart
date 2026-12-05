// Bank SMS -> ledger through the real AppState rules (in-memory store). Made-up names and numbers.
import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/data/models.dart';
import 'package:hisaab/data/sms_record.dart';
import 'package:hisaab/data/store.dart';
import 'package:hisaab/state/app_state.dart';
import 'package:hisaab/state/sms_intake.dart';

const bobDebit =
    'Rs.2500.00 Dr. from A/C XXXXXX1111 and Cr. to myself@oksbi. Ref:612345678901. AvlBal:Rs100.00(x). Not you? Call 1800-BOB';
const boiCredit = 'BOI -  Rs.2500.00 Credited to your Ac XX2222 on 05-12-26 by UPI ref No.612345678901Avl Bal 3000.00';
const sbiCopy = 'Dear SBI User, your A/c X2222-credited by Rs.2500 on 05Dec26 transfer from ME MYSELF Ref No 612345678901 -SBI';
const shop =
    'Rs.1,280.00 debited A/cXX2222 and credited to ASHA GENERAL STORE via UPI Ref No 698765432109 on 05Dec26. Call 1800 -BOI';

void main() {
  late AppState s;
  final now = DateTime(2026, 12, 5, 14);

  setUp(() async {
    s = AppState(MemoryLedgerStore(clock: () => now), clock: () => now);
    await s.load();
    await s.setSmsOn(true);
  });

  Future<SmsOutcome> sms(String from, String body) => s.takeSms(from, body, now);

  test('off by default: nothing happens until switched on', () async {
    final fresh = AppState(MemoryLedgerStore(clock: () => now), clock: () => now);
    await fresh.load();
    expect(fresh.smsOn, isFalse);
    expect((await fresh.takeSms('JK-BOIIND-S', shop, now)).kind, SmsOutcomeKind.skipped);
    expect(fresh.entries, isEmpty);
  });

  test('a shop payment is added once, even when the bank resends it', () async {
    final first = await sms('JK-BOIIND-S', shop);
    expect(first.kind, SmsOutcomeKind.added);
    expect(first.entry!.kind, EntryKind.spent);
    expect(first.entry!.paise, 128000);
    expect(first.entry!.title, 'Asha General Store');
    expect(first.entry!.method, 'UPI');
    expect((await sms('JD-BOIIND-S', shop)).kind, SmsOutcomeKind.duplicate);
    expect(s.entries.where((e) => !e.voided), hasLength(1));
  });

  test('transfer between own banks: the spend is undone, nothing counts', () async {
    final out = await sms('JK-BOBSMS-S', bobDebit);
    expect(out.kind, SmsOutcomeKind.added);
    final back = await sms('JM-BOIIND-S', boiCredit);
    expect(back.kind, SmsOutcomeKind.self);
    expect(back.notifyId, out.notifyId, reason: 'the second popup replaces the first');
    // The Google Pay (SBI) copy of the same transfer is a duplicate.
    expect((await sms('VA-SBIUPI-S', sbiCopy)).kind, SmsOutcomeKind.duplicate);
    expect(s.entries.where((e) => !e.voided), isEmpty);
    expect((await s.store.smsRecords(ref: '612345678901')).every((r) => r.status == SmsStatus.self), isTrue);
  });

  test('money in, then its SBI copy: counted once', () async {
    expect((await sms('JM-BOIIND-S', boiCredit)).kind, SmsOutcomeKind.added);
    expect((await sms('VA-SBIUPI-S', sbiCopy)).kind, SmsOutcomeKind.duplicate);
    final live = s.entries.where((e) => !e.voided).toList();
    expect(live, hasLength(1));
    expect(live.single.kind, EntryKind.received);
  });

  test('shop promos, requests and unknown senders never touch the ledger', () async {
    expect((await sms('AX-METROS-P', 'Rs.500 credited to your account. Shop now!')).kind, SmsOutcomeKind.skipped);
    expect((await sms('JD-WOWEAT-S', 'Rs. 50 has been credited to your wallet.')).kind, SmsOutcomeKind.review);
    expect(
      (await sms('JK-YESBNK-S', 'ROBOCO has requested money on your POP app. On approving, Rs.900 will be debited.')).kind,
      SmsOutcomeKind.skipped,
    );
    expect(s.entries, isEmpty);
    expect(await s.smsWaiting(), hasLength(1));
  });

  test('review list: approve once and trust the sender', () async {
    const body = 'Rs.300.00 debited from A/c XX9999 to CAFE via UPI Ref No 677788899900';
    expect((await sms('VM-NEWBNK-S', body)).kind, SmsOutcomeKind.review);
    final waiting = (await s.smsWaiting()).single;
    final out = await s.smsApprove(waiting, trustSender: true);
    expect(out.kind, SmsOutcomeKind.added);
    expect(s.smsTrusted, ['NEWBNK']);
    expect(await s.smsWaiting(), isEmpty);
  });

  test('"Not mine" undoes the entry', () async {
    final out = await sms('JK-BOIIND-S', shop);
    expect(await s.smsNotMine(out.entry!.gid), isTrue);
    expect(s.entries.where((e) => !e.voided), isEmpty);
    expect((await sms('JK-BOIIND-S', shop)).kind, SmsOutcomeKind.duplicate, reason: 'stays undone if resent');
  });

  test('catch-up: typed-in payments and own transfers start unticked', () async {
    await s.add(
      Entry(
        gid: newGid(),
        kind: EntryKind.spent,
        paise: 128000,
        title: 'Groceries',
        category: 'Groceries',
        method: 'PhonePe',
        at: now.subtract(const Duration(hours: 3)),
        createdAt: now,
      ),
    );
    const other = 'Rs.90.00 Dr. from A/C XXXXXX1111 and Cr. to tea.stall@ybl. Ref:612345000001. AvlBal:Rs1(x). -BOB';
    final rows = await s.smsCatchUp([
      (address: 'JK-BOIIND-S', body: shop, at: now),
      (address: 'JK-BOBSMS-S', body: bobDebit, at: now),
      (address: 'JM-BOIIND-S', body: boiCredit, at: now),
      (address: 'VA-SBIUPI-S', body: sbiCopy, at: now),
      (address: 'JK-BOBSMS-S', body: other, at: now),
      (address: 'AX-METROS-P', body: 'Rs.500 credited to your account', at: now),
    ]);
    expect(rows, hasLength(4)); // SBI copy and the promo are gone
    expect(rows.firstWhere((r) => r.title == 'Asha General Store').match, isNotNull);
    expect(rows.where((r) => r.self), hasLength(2));
    expect(rows.where((r) => r.selected).map((r) => r.title), ['Tea Stall']);
    expect(await s.smsAddPicked(rows), 1);
    expect(s.entries.where((e) => e.title == 'Tea Stall'), hasLength(1));
  });
}
