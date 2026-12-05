// Hisaab - personal money ledger. (c) 2026 BlackWolf.

/// Who is allowed to move money in Hisaab by SMS.
///
/// Indian business SMS come from headers like "JK-BOBSMS-S": a 2-letter route prefix, the
/// sender's code, and a tag (S = service, T = transactional, P = promotional, G = government).
/// Only the code matters for trust; shops sending "Rs.500 credited to your account" promos
/// (Metro Shoes, Bewakoof...) are never on this list, which is why it is a list and not keywords.
library;

/// "JK-BOBSMS-S" -> (code: "BOBSMS", tag: "S"). Null for phone numbers, numeric short codes
/// and anything that isn't a business header.
({String code, String tag})? smsHeader(String address) {
  final m = RegExp(r'^(?:[A-Za-z]{2}-)?([A-Za-z0-9]{3,9})(?:-([A-Za-z]))?$').firstMatch(address.trim());
  if (m == null) return null;
  final code = m[1]!.toUpperCase();
  if (RegExp(r'^\d+$').hasMatch(code)) return null; // short codes like 57575022: delivery OTPs, not banks
  return (code: code, tag: (m[2] ?? '').toUpperCase());
}

/// Promotional and government headers never carry a real payment.
bool isPromoOrGov(String tag) => tag == 'P' || tag == 'G';

/// Bank and payment-app sender codes Hisaab trusts out of the box, with a short name for the popup.
/// Anything else that looks like a payment goes to "Looks like a payment?" in Settings, where it
/// can be trusted with one tap.
const knownBankSenders = <String, String>{
  'BOBSMS': 'Bank of Baroda',
  'BOBTXN': 'Bank of Baroda',
  'BOIIND': 'Bank of India',
  'SBIUPI': 'SBI',
  'SBIINB': 'SBI',
  'SBIPSG': 'SBI',
  'CBSSBI': 'SBI',
  'ATMSBI': 'SBI',
  'HDFCBK': 'HDFC Bank',
  'ICICIT': 'ICICI Bank',
  'ICICIB': 'ICICI Bank',
  'AXISBK': 'Axis Bank',
  'KOTAKB': 'Kotak',
  'IDFCFB': 'IDFC FIRST',
  'YESBNK': 'YES Bank',
  'PNBSMS': 'PNB',
  'CANBNK': 'Canara Bank',
  'UNIONB': 'Union Bank',
  'INDBNK': 'Indian Bank',
  'FEDBNK': 'Federal Bank',
  'INDUSB': 'IndusInd',
  'AUBANK': 'AU Bank',
  'SLCBNK': 'slice',
  'PHONPE': 'PhonePe',
  'PAYTMB': 'Paytm Bank',
  'AIRBNK': 'Airtel Bank',
};

/// Short bank name for a sender code ("BOBSMS" -> "Bank of Baroda"); the code itself when unknown.
String bankLabel(String code) => knownBankSenders[code] ?? code;
