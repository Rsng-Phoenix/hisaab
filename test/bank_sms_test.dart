// Paid for someone, money from someone, set aside, and bank balances. Made-up names and numbers.
import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/data/split.dart';
import 'package:hisaab/data/store.dart';
import 'package:hisaab/logic/sms_parser.dart';
import 'package:hisaab/state/app_state.dart';
import 'package:hisaab/state/banks.dart';
import 'package:hisaab/state/splits.dart';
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
      final asha = await s.ensurePerson('Asha');
      await s.savePay(Pay(id: newGid(), at: now, from: asha.id, to: me, paise: 3200000, kind: PayKind.keep));
      expect(s.bankTotal - s.theirsTotal, 763700 - 3200000);
    });
  });

  group('SMS popups', () {
    setUp(() => s.setSmsOn(true));

    test('money sent to your own UPI ID is a move between accounts, not spending', () async {
      await s.setOwnUpi('myname-1@okicici', true);
      final out = await s.takeSms('JD-BOBSMS-S', toMyIcici, now);
      expect(out.kind, SmsOutcomeKind.self);
      expect(s.entries, isEmpty);
    });
  });
}
