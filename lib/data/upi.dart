// Hisaab - personal money ledger. (c) 2026 BlackWolf.

/// One of your UPI IDs, labelled by the app it lives in (PhonePe, GPay, POP, Amazon Pay...).
/// Banks a UPI ID can be linked to (short names, as people say them). Pick-list for the UPI editor.
const upiBanks = [
  'BOI',
  'BOB',
  'SBI',
  'HDFC',
  'ICICI',
  'Axis',
  'Kotak',
  'PNB',
  'Canara',
  'Union',
  'IDFC First',
  'Yes Bank',
  'IndusInd',
  'Federal',
  'Other',
];

class UpiId {
  const UpiId({required this.app, required this.vpa, this.name = '', this.bank = ''});
  final String app;
  final String vpa;
  final String name; // name shown to the payer
  final String bank; // which bank account the money lands in (BOI, BOB...)

  /// "GPay · BOI". Without a bank, the ID itself tells two GPay IDs apart.
  String get label => '$app · ${bank.isNotEmpty ? bank : vpa}';

  Map<String, String> toJson() => {'app': app, 'vpa': vpa, 'name': name, 'bank': bank};
  static UpiId fromJson(Map<String, dynamic> j) => UpiId(
    app: j['app'] as String? ?? 'UPI',
    vpa: j['vpa'] as String,
    name: j['name'] as String? ?? '',
    bank: j['bank'] as String? ?? '',
  );
}

/// Standard UPI payment link; every UPI app understands it (QR codes carry the same text).
String upiLink({required String vpa, String name = '', int? paise, String note = ''}) {
  final q = <String, String>{
    'pa': vpa,
    if (name.isNotEmpty) 'pn': name,
    if (paise != null && paise > 0) 'am': (paise / 100).toStringAsFixed(2),
    'cu': 'INR',
    if (note.isNotEmpty) 'tn': note,
  };
  return Uri(scheme: 'upi', host: 'pay', queryParameters: q).toString();
}

/// A UPI ID looks like name@bank (letters, digits, dot, dash, underscore before the @).
bool validVpa(String v) => RegExp(r'^[a-zA-Z0-9.\-_]{2,256}@[a-zA-Z][a-zA-Z0-9.\-]{1,64}$').hasMatch(v.trim());
