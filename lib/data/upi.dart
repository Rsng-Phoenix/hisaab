// Hisaab - personal money ledger. (c) 2026 BlackWolf.

/// One of your UPI IDs, labelled by the app it lives in (PhonePe, GPay, POP, Amazon Pay...).
class UpiId {
  const UpiId({required this.app, required this.vpa, this.name = ''});
  final String app;
  final String vpa;
  final String name; // name shown to the payer

  Map<String, String> toJson() => {'app': app, 'vpa': vpa, 'name': name};
  static UpiId fromJson(Map<String, dynamic> j) =>
      UpiId(app: j['app'] as String? ?? 'UPI', vpa: j['vpa'] as String, name: j['name'] as String? ?? '');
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
