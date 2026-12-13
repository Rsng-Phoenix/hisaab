// Hisaab - personal money ledger. (c) 2026 BlackWolf.

/// Reads one bank SMS and says whether money moved, which way, how much, and the reference number.
///
/// Pure Dart, no phone APIs, so every message format is covered by plain unit tests
/// (test/sms_parser_test.dart). Who sent the SMS is checked separately (data/sms_senders.dart):
/// this only reads the text.
library;

enum SmsDirection { debit, credit }

/// How the money moved, as far as the SMS says. A bank SMS never says which UPI app paid.
enum SmsChannel { upi, card, bank, giftCard }

class SmsTxn {
  const SmsTxn({
    required this.direction,
    required this.paise,
    required this.channel,
    this.ref,
    this.account,
    this.party,
    this.refund = false,
    this.balance,
  });

  final SmsDirection direction;
  final int paise;
  final SmsChannel channel;

  /// UPI / bank reference. The same payment carries the same number in every SMS about it:
  /// a resent SMS, the Google Pay (SBI) copy, and the other leg of a transfer between your own banks.
  final String? ref;

  /// Last digits of your account ("1234"), when the SMS shows them.
  final String? account;

  /// Who was paid / who paid: a name ("Sri Lakshmi Juice Center") or a UPI ID ("zomato@paytm").
  final String? party;

  /// The text calls it a refund or reversal.
  final bool refund;

  /// Money left in the account after this, when the SMS says ("AvlBal:Rs533.94").
  final int? balance;

  bool get isDebit => direction == SmsDirection.debit;
}

/// Either a transaction or the reason this SMS is not one.
class SmsReading {
  const SmsReading.txn(SmsTxn this.txn) : skip = null;
  const SmsReading.skip(String this.skip) : txn = null;
  final SmsTxn? txn;
  final String? skip;
}

RegExp _r(String s) => RegExp(s, caseSensitive: false);

/// Never money that has moved: codes, requests waiting for approval, failures, promises.
final _skips = <(String, RegExp)>[
  ('otp', _r(r'\bOTP\b|one[- ]time password|verification code')),
  (
    'request',
    _r(r'requested money|has requested|request(?:ed)? for|collect request|on approv|to approve|received (?:a )?request'),
  ),
  ('failed', _r(r'\bfailed\b|\bdeclined\b|unsuccessful|\binvalid\b|incorrect|could not be|not (?:be )?processed')),
  (
    'not yet',
    _r(r'will (?:be (?:debited|credited|deducted|refunded)|reflect)|to be credited|ready to be|can be credited|is due|due (?:on|date)'),
  ),
  ('payment link', _r(r'please complete the (?:transaction|payment)|premium generated')),
];

final _debitVerb = _r(r'\b(?:debited|paid|spent|withdrawn|deducted)\b|\bDr\.?(?=\s*from)|\bsent(?=\s+(?:from|to)\b)');
final _creditVerb = _r(r'\b(?:credited|received|deposited)\b');

/// Rs.1,277.05 / INR 500 / ₹250. Not "Rs899_90D" (a Jio plan name).
final _money = _r(r'(?:Rs\.?|INR|₹)\s*([\d,]*\d(?:\.\d{1,2})?)(?![\d_A-Za-z])');
final _balanceBefore = _r(r'(?:bal|balance|limit|amt)\s*[:.]?\s*$');

/// "AvlBal:Rs533.94", "AvlBal: Rs16508.94", "Avl Bal 25614.66", "Available Balance: INR 1,200".
final _balance = _r(
  r'(?<![A-Za-z])(?:Avl\.?\s*Bal(?:ance)?|Avail(?:able)?\.?\s*Bal(?:ance)?)\s*(?:is\s*)?[:.\-]?\s*(?:Rs\.?|INR|₹)?\s*([\d,]*\d(?:\.\d{1,2})?)',
);

final _refPatterns = [
  _r(r'\bRef(?:erence)?\.?\s*(?:No\.?|ID|Number)?\s*[:.\-]?\s*(\d{6,})'),
  _r(r'\bRRN\s*[:.\-]?\s*(\d{6,})'),
  _r(r'\bUPI/(\d{9,})'),
  _r(r'\bUTR\s*(?:No\.?)?\s*[:.\-]?\s*([A-Z0-9]{8,})'),
  _r(r'\bNEFTINWARD\s*([A-Z0-9]{8,})'),
];

final _account = _r(r'\b(?:A/?C|Acct|Account)(?:\s*no\.?)?\s*[:.]?\s*[X*.]+\s*(\d{3,6})');

/// Where the name / UPI ID sits in each bank's wording, most specific first.
final _partyPatterns = [
  _r(r'\bCr\. to (\S+?)\.?\s+Ref'), // BOB: Dr. from A/C .. and Cr. to name@upi. Ref:
  _r(r'\bcredited to (.+?) via UPI'), // BOI: debited A/c.. and credited to NAME via UPI
  _r(r'\bcollect req by (\S+?)\s+-?Ref'),
  _r(r'\btransfer (?:from|to) (.+?)\s+Ref'), // SBI
  _r(r'\bgift card to (.+?) on '), // PhonePe gift card
  _r(r'\bsent from .*? to (.+?)\s*\(UPI Ref'), // slice (money out)
  _r(r'\bfrom (.+?)\s*\(UPI Ref'), // BOI UPI (older)
  _r(r'\bfrom (.+?) via UPI'), // slice (money in)
  _r(r'\bNEFTINWARD\s*\S*?/(.+?)\s*\.?\s*Avl'),
  _r(r'\bCredited\(TRF\)\s*(?:BY\s+)?(?:TR FROM\s+)?(.+?)\s+in your A'),
  _r(r'\bDebited\(TRF\)\s*(.+?)\s+in your A'),
  _r(r'\bAPBS CR INW - (.+?)\s+\d'),
  _r(r'\bDebited to Your Ac \S+ from (.+?)\s+ON\b'),
  _r(r'\b(?:paid|sent) (?:Rs\.?|INR|₹)\s*[\d,.]+ to (.+?)(?:\s+on\b|\s+via\b|\.|$)'),
];

/// Reads one SMS body. The sender is checked by the caller.
SmsReading readBankSms(String body) {
  final text = body.replaceAll(RegExp(r'\s+'), ' ').trim();
  for (final (why, re) in _skips) {
    if (re.hasMatch(text)) return SmsReading.skip(why);
  }

  final d = _debitVerb.firstMatch(text)?.start;
  final c = _creditVerb.firstMatch(text)?.start;
  if (d == null && c == null) return const SmsReading.skip('no transaction');
  // "debited A/c.. and credited to NAME" is a debit: whichever word comes first decides.
  final direction = (d != null && (c == null || d < c)) ? SmsDirection.debit : SmsDirection.credit;

  int? paise;
  for (final m in _money.allMatches(text)) {
    if (_balanceBefore.hasMatch(text.substring(0, m.start))) continue; // "Avl Bal Rs 9,000"
    paise = _toPaise(m[1]!);
    break;
  }
  if (paise == null || paise <= 0) return const SmsReading.skip('no amount');

  String? ref;
  for (final re in _refPatterns) {
    final m = re.firstMatch(text);
    if (m != null) {
      ref = m[1]!.toUpperCase();
      break;
    }
  }

  String? party;
  for (final re in _partyPatterns) {
    final m = re.firstMatch(text);
    if (m != null) {
      party = m[1]!.trim();
      break;
    }
  }
  // Bank codes like "P01UPI/1234/5678/RRC" are not a name.
  if (party != null && (!RegExp(r'[A-Za-z]{3}').hasMatch(party) || RegExp(r'^[A-Z0-9/]+$').hasMatch(party))) {
    party = null;
  }

  final channel = RegExp(r'gift card', caseSensitive: false).hasMatch(text)
      ? SmsChannel.giftCard
      : RegExp(r'\bUPI\b|\bVPA\b|@', caseSensitive: false).hasMatch(text)
      ? SmsChannel.upi
      : RegExp(r'\bcard\b', caseSensitive: false).hasMatch(text)
      ? SmsChannel.card
      : SmsChannel.bank;

  return SmsReading.txn(
    SmsTxn(
      direction: direction,
      paise: paise,
      channel: channel,
      ref: ref,
      account: _account.firstMatch(text)?[1],
      party: (party == null || party.isEmpty) ? null : party,
      refund: RegExp(r'refund|revers', caseSensitive: false).hasMatch(text),
      balance: switch (_balance.firstMatch(text)) {
        final m? => _toPaise(m[1]!),
        null => null,
      },
    ),
  );
}

int _toPaise(String s) {
  final clean = s.replaceAll(',', '');
  final parts = clean.split('.');
  final whole = int.tryParse(parts[0]) ?? 0;
  final frac = parts.length > 1 ? int.parse('${parts[1]}0'.substring(0, 2)) : 0;
  return whole * 100 + frac;
}

/// What the ledger line is called: a clean name, or a plain label when the SMS has none.
String smsTitle(SmsTxn t) {
  final p = t.party;
  if (p != null && RegExp(r'chrg|charge|\bGST\b', caseSensitive: false).hasMatch(p)) return 'Bank charges';
  if (p == null) return t.isDebit ? (t.channel == SmsChannel.upi ? 'UPI payment' : 'Bank payment') : 'Money received';

  // A UPI ID: "zomatoorder1@paytm", or "name oksbi" when the bank dropped the @.
  final vpa = RegExp(r'^([\w.\-]+)(?:@[\w.]+|\s+ok\w+|\s+ibl|\s+ybl|\s+axl)$').firstMatch(p);
  if (vpa != null) {
    final local = vpa[1]!;
    final codeLike = RegExp(
      r'^(?:paytmqr|paytm[.\-]|q\d|bharatpe|gpay-|pinelabs|cf\.|mab\.|upiqr|\d)',
      caseSensitive: false,
    ).hasMatch(local);
    if (codeLike) return t.isDebit ? 'UPI payment' : 'Money received';
    // "zomatoorder1.gpay" -> "Zomatoorder", "upiswiggy" -> "Swiggy": drop digits and payment-gateway words.
    final words = local
        .split(RegExp(r'[._\-]+'))
        .map((w) => w.replaceAll(RegExp(r'\d'), '').toLowerCase())
        .map((w) => w.length >= 7 && RegExp(r'^(?:pay|upi)').hasMatch(w) ? w.substring(3) : w)
        .where((w) => w.length > 1 && !_gatewayWords.contains(w))
        .map(_cap)
        .join(' ');
    return words.isEmpty ? (t.isDebit ? 'UPI payment' : 'Money received') : words;
  }

  // "C P GIRISH HEGDE" -> "C P Girish Hegde"; mixed case is kept as the bank wrote it.
  final cleaned = p.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (cleaned == cleaned.toUpperCase()) return cleaned.split(' ').map(_cap).join(' ');
  return cleaned;
}

const _gatewayWords = {'gpay', 'payu', 'cf', 'paytm', 'rzp', 'razorpay', 'juspay', 'upi', 'pay', 'bhim', 'ok'};

String _cap(String w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1).toLowerCase();
