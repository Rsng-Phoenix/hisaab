// Paid for someone, money from someone, set aside, and bank balances. Made-up names and numbers.
import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/data/models.dart';
import 'package:hisaab/data/owe.dart';
import 'package:hisaab/data/store.dart';
import 'package:hisaab/logic/sms_parser.dart';
import 'package:hisaab/state/app_state.dart';
import 'package:hisaab/state/banks.dart';
import 'package:hisaab/state/owes.dart';
import 'package:hisaab/state/sms_intake.dart';

const bobSpend =
    'Rs.176.00 Dr. from A/C XXXXXX1111 and Cr. to snackshop.payu@mairtel. Ref:612340000001. '
    'AvlBal:Rs533.94(2026:12:14 12:12:10). Not you? Call 18005700/5000-BOB';
const bobIn =
    'Dear BOB UPI User: Your account is credited with INR 4924.00 on 2026-12-14 11:08:24 PM by UPI Ref No '
    '612340000002; AvlBal: Rs5457.94 - BOB';
const boiSpend =
    'Rs.700.00 debited A/cXX2222 and credited to CITY GIFT CENTRE via UPI Ref No 612340000003 on 14Dec26. '
    'Call 18001031906, if not done by you. -BOI';
const boiIn =
    'BOI - Rs 25,000.00 Credited in your Ac XX2222 on 30-11-2026 By NEFTINWARD IN00000000000001/ACME PVT .Avl Bal 25614.66';
const toMyIcici =
    'Rs.5000.00 Dr. from A/C XXXXXX1111 and Cr. to myname-1@okicici. Ref:612340000004. '
    'AvlBal:Rs10466.34(2026:12:07 02:38:34). Not you? Call 18005700/5000-BOB';

void main() {
  late AppState s;
  var now = DateTime(2026, 12, 14, 12);

  setUp(() async {
    now = DateTime(2026, 12, 14, 12);
    s = AppState(MemoryLedgerStore(clock: () => now), clock: () => now);
    await s.load();
    await s.saveProfile(s.profile.copyWith(monthlyPaise: 6000000, salaryDay: 1, onboarded: true));
  });

  Future<Entry> spend(int rupees, String title) => s.add(
    Entry(
      gid: newGid(),
      kind: EntryKind.spent,
      paise: rupees * 100,
      title: title,
      category: 'Food',
      method: 'UPI',
      at: now,
      createdAt: now,
    ),
  );

  Future<Entry> income(int rupees, String title) => s.add(
    Entry(
      gid: newGid(),
      kind: EntryKind.received,
      paise: rupees * 100,
      title: title,
      category: 'Other',
      method: 'UPI',
      at: now,
      createdAt: now,
    ),
  );

  int spentThisMonth() => s.picture(s.currentPeriod).spent;
  int inThisMonth() => s.picture(s.currentPeriod).moneyIn;

  group('bank SMS balance text', () {
    test('BOB, BOI and glued-on balances are read; a BOI spend has none', () {
      expect(readBankSms(bobSpend).txn!.balance, 53394);
      expect(readBankSms(bobSpend).txn!.paise, 17600, reason: 'the balance is not the amount');
      expect(readBankSms(bobIn).txn!.balance, 545794);
      expect(readBankSms(boiIn).txn!.balance, 2561466);
      expect(readBankSms(boiSpend).txn!.balance, isNull);
      expect(
        readBankSms(
          'BOI - Rs.2500.00 Credited to your Ac XX2222 on 05-12-26 by UPI ref No.612345678901Avl Bal 3000.00',
        ).txn!.balance,
        300000,
      );
    });
  });

  group('for someone', () {
    test('their part leaves your spending and lands on Owes me', () async {
      final e = await spend(1000, 'Dinner');
      final saved = await s.payFor(e, {'Ravi': 50000});
      expect(saved.others, 50000);
      expect(saved.mine, 50000);
      expect(spentThisMonth(), 50000);
      expect(s.oweNamed('Ravi')!.paise, 50000);
      expect(s.owedTotal, 50000);
    });

    test('two people, whole amount theirs: nothing is your spending', () async {
      final e = await spend(1000, 'Tickets');
      await s.payFor(e, {'Ravi': 50000, 'Meena': 50000});
      expect(spentThisMonth(), 0);
      expect(s.owedTotal, 100000);
    });

    test('for someone whose money you keep: what you borrowed goes down first, then their money', () async {
      await s.setOwe(name: 'Asha', paise: 0, held: 3200000, back: 871200);
      final e = await spend(10000, 'Laptop bag for Asha');
      await s.payFor(e, {'Asha': 1000000});
      final a = s.oweNamed('Asha')!;
      expect(a.back, 0);
      expect(a.held, 3200000 - (1000000 - 871200));
      expect(a.paise, 0);
      expect(spentThisMonth(), 0);
      expect(s.payForPreview('Asha', 100000), contains("out of Asha's money"));
    });

    test('splitting again replaces the old split; voiding takes it all back out', () async {
      final e = await spend(900, 'Cab');
      var saved = await s.payFor(e, {'Ravi': 30000});
      saved = await s.payFor(saved, {'Ravi': 60000});
      expect(s.oweNamed('Ravi')!.paise, 60000, reason: 'not 90000: the first split was replaced');
      expect(spentThisMonth(), 30000);
      await s.setVoid(saved, true);
      expect(s.oweNamed('Ravi'), isNull, reason: 'Ravi only existed because of this payment');
      expect(s.byGid(e.gid)!.others, 0);
      expect(spentThisMonth(), 0);
    });

    test('All mine puts it back in your spending', () async {
      final e = await spend(400, 'Lunch');
      final saved = await s.payFor(e, {'Meena': 20000});
      await s.clearOthers(saved);
      expect(spentThisMonth(), 40000);
      expect(s.oweNamed('Meena'), isNull);
    });
  });

  group('from someone', () {
    test('paying back is not income; extra is kept as their money', () async {
      await s.saveOwe(name: 'Meena', paise: 492400);
      final e = await income(5000, 'Money received');
      final saved = await s.takeFrom(e, 'Meena', 500000, OweIn.back);
      expect(saved.mine, 0);
      expect(inThisMonth(), 6000000, reason: 'salary only');
      final m = s.oweNamed('Meena')!;
      expect(m.paise, 0);
      expect(m.held, 7600);
    });

    test('borrowed money is to return, not income', () async {
      final e = await income(11000, 'Money received');
      await s.takeFrom(e, 'Asha', 1100000, OweIn.borrow);
      expect(s.oweNamed('Asha')!.back, 1100000);
      expect(s.theirsTotal, 1100000);
      expect(inThisMonth(), 6000000);
    });

    test('Paid back on the tab removes a settled person; Undo restores them', () async {
      await s.saveOwe(name: 'Ravi', paise: 80000);
      final before = await s.settleOwe(s.oweNamed('Ravi')!.id);
      expect(s.oweNamed('Ravi'), isNull);
      await s.restoreOwe(before!);
      expect(s.oweNamed('Ravi')!.paise, 80000);
    });
  });

  group('bank balance', () {
    test('typed once, then SMS move it; a balance in the SMS sets it exactly; older SMS change nothing', () async {
      await s.setBank('Bank of Baroda', 70994);
      await s.setBank('Bank of India', 763700);
      expect(s.bankTotal, 834694);
      await s.setSmsOn(true);
      now = DateTime(2026, 12, 14, 13);
      await s.takeSms('JD-BOBSMS-S', bobSpend, now);
      expect(s.banks.firstWhere((b) => b.name == 'Bank of Baroda').paise, 53394);
      expect(s.banks.firstWhere((b) => b.name == 'Bank of Baroda').digits, '1111');
      await s.takeSms('CP-BOIIND-S', boiSpend, now);
      expect(s.banks.firstWhere((b) => b.name == 'Bank of India').paise, 693700);
      // An SMS from before the typed figure is already inside it.
      await s.takeSms('JM-BOIIND-S', boiIn, DateTime(2026, 11, 30, 19));
      expect(s.banks.firstWhere((b) => b.name == 'Bank of India').paise, 693700);
    });

    test('others money is shown apart from yours', () async {
      await s.setBank('Bank of India', 763700);
      await s.setOwe(name: 'Asha', paise: 0, held: 3200000);
      expect(s.bankTotal - s.theirsTotal, 763700 - 3200000);
    });
  });

  group('SMS popups', () {
    setUp(() => s.setSmsOn(true));

    test('money in that is exactly what one person owes asks if they are paying back', () async {
      await s.saveOwe(name: 'Meena', paise: 492400);
      final out = await s.takeSms('JM-BOBSMS-S', bobIn, now);
      expect(out.kind, SmsOutcomeKind.added);
      expect(out.payback?.name, 'Meena');
    });

    test('mark a payment for Ravi once: the next one to the same UPI ID asks about Ravi', () async {
      String toRavi(String ref, int rs) =>
          'Rs.$rs.00 Dr. from A/C XXXXXX1111 and Cr. to ravi.k@okaxis. Ref:$ref. AvlBal:Rs900.00(x). Not you? Call 1800-BOB';
      final first = await s.takeSms('JD-BOBSMS-S', toRavi('111111111111', 300), now);
      expect(first.person, isNull);
      await s.payFor(first.entry!, {'Ravi': 30000});
      final next = await s.takeSms('JD-BOBSMS-S', toRavi('222222222222', 120), now);
      expect(next.person?.name, 'Ravi');
      // "Yes, for Ravi" on the popup does this:
      await s.payFor(next.entry!, {'Ravi': next.entry!.paise});
      expect(s.oweNamed('Ravi')!.paise, 42000);
      expect(spentThisMonth(), 0);
    });

    test('money sent to your own UPI ID is a move between accounts, not spending', () async {
      await s.setOwnUpi('myname-1@okicici', true);
      final out = await s.takeSms('JD-BOBSMS-S', toMyIcici, now);
      expect(out.kind, SmsOutcomeKind.self);
      expect(s.entries, isEmpty);
    });
  });
}
