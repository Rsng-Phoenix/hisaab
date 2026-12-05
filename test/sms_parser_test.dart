// Bank SMS formats seen on a real phone (Dec 2026), rewritten with made-up names, numbers and amounts.
import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/data/sms_senders.dart';
import 'package:hisaab/logic/sms_parser.dart';

SmsTxn txn(String body) {
  final r = readBankSms(body);
  expect(r.txn, isNotNull, reason: 'skipped as "${r.skip}": $body');
  return r.txn!;
}

String skip(String body) {
  final r = readBankSms(body);
  expect(r.txn, isNull, reason: 'read as a payment: $body');
  return r.skip!;
}

void main() {
  group('sender headers', () {
    test('bank codes, tags, and things that are not banks', () {
      expect(smsHeader('JK-BOBSMS-S'), (code: 'BOBSMS', tag: 'S'));
      expect(smsHeader('VM-HDFCBK'), (code: 'HDFCBK', tag: ''));
      expect(smsHeader('AX-METROS-P')!.tag, 'P');
      expect(isPromoOrGov('P'), isTrue);
      expect(isPromoOrGov('G'), isTrue);
      expect(smsHeader('+919800000000'), isNull);
      expect(smsHeader('57575022'), isNull); // numeric short code (delivery OTPs)
      expect(knownBankSenders.containsKey('BOIIND'), isTrue);
      expect(knownBankSenders.containsKey('METROS'), isFalse);
    });
  });

  group('debits', () {
    test('Bank of Baroda UPI', () {
      final t = txn(
        'Rs.250.00 Dr. from A/C XXXXXX1111 and Cr. to chaiwala42@ybl. Ref:612345678901. '
        'AvlBal:Rs5432.10(2026:12:05 14:02:11). Not you? Call 18005700/18005000-BOB',
      );
      expect(t.isDebit, isTrue);
      expect(t.paise, 25000);
      expect(t.ref, '612345678901');
      expect(t.account, '1111');
      expect(t.party, 'chaiwala42@ybl');
      expect(t.channel, SmsChannel.upi);
      expect(smsTitle(t), 'Chaiwala');
    });

    test('Bank of India UPI (says "debited ... credited to": still a debit)', () {
      final t = txn(
        'Rs.1,280.00 debited A/cXX2222 and credited to ASHA GENERAL STORE via UPI Ref No 698765432109 on 05Dec26. '
        'Call 18001031906 if not done by you. -BOI',
      );
      expect(t.isDebit, isTrue);
      expect(t.paise, 128000);
      expect(t.ref, '698765432109');
      expect(smsTitle(t), 'Asha General Store');
    });

    test('Bank of India collect request that was paid', () {
      final t = txn(
        'BOI UPI -VPA someone@oksbi linked to Bank of India a/c XXXXXXXX2222 debited Rs.1.00 '
        'for collect req by trainbooking@hdfcbank -Ref 611122233344',
      );
      expect(t.isDebit, isTrue);
      expect(t.paise, 100);
      expect(t.party, 'trainbooking@hdfcbank');
    });

    test('bank charges', () {
      final t = txn(
        'BOI -  Rs 17.70 Debited(TRF) SMSChrgsJUL-SEP26 GST 2.70 CUST in your Ac XX2222 on 01-10-2026 .Avl BalRs 900.00.',
      );
      expect(t.isDebit, isTrue);
      expect(t.paise, 1770);
      expect(t.ref, isNull);
      expect(smsTitle(t), 'Bank charges');
    });

    test('slice money out', () {
      final t = txn(
        'Rs. 7,600 sent from a/c xx3333 on 26-Jul-26 to RAVI KUMAR (UPI Ref: 620011122233). Not you? Call 08048329999 - slice',
      );
      expect(t.isDebit, isTrue);
      expect(t.paise, 760000);
      expect(smsTitle(t), 'Ravi Kumar');
    });

    test('PhonePe gift card', () {
      final t = txn(
        "You've paid Rs.640 via PhonePe gift card to City Mart on Nov 20 2026 at 7:10 PM. Not you? Call us on 08068727374 "
        'Remaining balance Rs.360',
      );
      expect(t.isDebit, isTrue);
      expect(t.paise, 64000);
      expect(t.channel, SmsChannel.giftCard);
      expect(smsTitle(t), 'City Mart');
    });

    test('QR / gateway UPI IDs get a plain title', () {
      for (final vpa in ['paytmqr1abc2@paytm', 'q123456789@ybl', '9800000000@axl', 'bharatpe.90@fbpe']) {
        final t = txn('Rs.50.00 Dr. from A/C XXXXXX1111 and Cr. to $vpa. Ref:612345678902. AvlBal:Rs100(x). -BOB');
        expect(smsTitle(t), 'UPI payment', reason: vpa);
      }
      final z = txn('Rs.50.00 Dr. from A/C XXXXXX1111 and Cr. to foodorder1.gpay@okpayaxis. Ref:612345678903. -BOB');
      expect(smsTitle(z), 'Foodorder');
    });
  });

  group('credits', () {
    test('Bank of India UPI', () {
      final t = txn('BOI -  Rs.500.00 Credited to your Ac XX2222 on 05-12-26 by UPI ref No.633344455566Avl Bal 1500.00');
      expect(t.isDebit, isFalse);
      expect(t.paise, 50000);
      expect(t.ref, '633344455566');
      expect(smsTitle(t), 'Money received');
    });

    test('Bank of Baroda UPI (no account number)', () {
      final t = txn(
        'Dear BOB UPI User: Your account is credited with INR 1200.00 on 2026-12-05 09:12:01 PM by UPI Ref No 644455566677; '
        'AvlBal: Rs3000.00 - BOB',
      );
      expect(t.isDebit, isFalse);
      expect(t.paise, 120000);
      expect(t.account, isNull);
      expect(t.ref, '644455566677');
    });

    test('Bank of India UPI, older wording with the payer UPI ID', () {
      final t = txn(
        'BOI UPI - Your a/c no. XX2222 is credited for Rs. 879.00 on 11Feb26 from friend.one@okhdfcbank (UPI Ref no 655566677788)',
      );
      expect(t.isDebit, isFalse);
      expect(t.party, 'friend.one@okhdfcbank');
      expect(smsTitle(t), 'Friend One');
    });

    test('salary by NEFT', () {
      final t = txn(
        'BOI -  Rs 25,000.00 Credited in your Ac XX2222 on 30-11-2026 By NEFTINWARD N33426123456/ACME PVT LTD .Avl Bal 26000.00',
      );
      expect(t.isDebit, isFalse);
      expect(t.paise, 2500000);
      expect(t.channel, SmsChannel.bank);
      expect(smsTitle(t), 'Acme Pvt Ltd');
    });

    test('SBI (Google Pay) copy and transfers in', () {
      final t = txn(
        'Dear SBI User, your A/c X2222-credited by Rs.6000 on 02Jul26 transfer from MEERA SHARMA Ref No 666677788899 -SBI',
      );
      expect(t.isDebit, isFalse);
      expect(t.ref, '666677788899');
      expect(smsTitle(t), 'Meera Sharma');
    });

    test('bank transfers, subsidy and odd codes', () {
      expect(smsTitle(txn('BOI -  Rs 17500.00 Credited(TRF)BY SITA DEVI in your Ac XX4444 on 13-02-2026. .Avl BalRs 2.')), 'Sita Devi');
      expect(
        smsTitle(txn('BOI -  Rs 45050.00 Credited(TRF)BY TR FROM SITA DEVI in your Ac XX4444 on 17-06-2026. .Avl BalRs 4.')),
        'Sita Devi',
      );
      expect(
        smsTitle(txn('BOI -  Rs 199.00 Credited(TRF)P01UPI/1234/5678/RRC in your Ac XX2222 on 11-06-2026. .Avl BalRs 3.')),
        'Money received',
      );
      final lpg = txn(
        'BOI -  Rs 34.91 has been Credited(APBS) in your account XXXX4444 - APBS CR INW - HPCL LPG SUBSIDY 1 on 06-02-2026Avl Bal 5',
      );
      expect(lpg.paise, 3491);
      expect(smsTitle(lpg), 'Hpcl Lpg Subsidy');
    });

    test('balance is never taken as the amount', () {
      final t = txn('Avl Bal Rs 9,000.00. Rs 300.00 debited from A/c XX1111 to SHOP via UPI Ref No 677788899900');
      expect(t.paise, 30000);
    });
  });

  group('not payments', () {
    test('OTPs, requests, failures, setup, promises', () {
      expect(skip('123456 is your OTP for a transaction of Rs.500 at SHOP. Do not share. -BOB'), 'otp');
      expect(
        skip('Landline Bills has requested money through Google-pay. On approval, Rs 499 will be debited from your Bank Account-ICICI Bank.'),
        'request',
      );
      expect(
        skip(
          'Dear Customer, BUS CO has requested money from you on your POP app. On approving the request, Rs.900 will be debited from account.',
        ),
        'request',
      );
      expect(
        skip('BOI UPI - Dear Customer, You have entered Invalid/Incorrect UPI PIN. Please try again (UPI Ref no 611111111111).'),
        'failed',
      );
      expect(skip('Payment of Rs. 299 has failed for your mobile. Any amount, if debited will be refunded within a day.'), 'failed');
      expect(skip('Up to Rs.50,000 is ready to be credited. EMI from Rs.999. Complete KYC'), 'not yet');
      expect(skip('Please complete the transaction of Rs. 778 for your insurance policy: https://x.y Link is valid till 12 am'), 'payment link');
      expect(skip('UPI-Mandate successfully Revoked  by Google Play for Rs199.00 -SBI'), 'no transaction');
      expect(skip('UPI Activated! You have linked your Bank A/c to UPI on Google Pay. NEVER share OTP, PIN.'), 'otp');
      expect(skip('Dear customer, limit of your debit card X1234 has been updated successfully.'), 'no transaction');
      expect(skip('Your plan Rs899_90D_2GB/D for Jio Number 9800000000 has expired. You have already recharged.'), 'no transaction');
    });
  });
}
