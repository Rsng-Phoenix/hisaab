// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:intl/intl.dart';

/// Money is always stored as whole paise (int) so sums never drift.
final _inr0 = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
final _inr2 = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);
final _plain0 = NumberFormat.decimalPattern('en_IN');

String rupees(int paise, {bool sign = false}) {
  final neg = paise < 0;
  final abs = paise.abs();
  final s = abs % 100 == 0 ? _inr0.format(abs ~/ 100) : _inr2.format(abs / 100);
  if (neg) return '−$s';
  if (sign && paise > 0) return '+$s';
  return s;
}

/// Short form for tight spots: ₹1.2L, ₹45.3K.
String rupeesShort(int paise) {
  final r = paise.abs() / 100;
  final neg = paise < 0 ? '−' : '';
  if (r >= 10000000) return '$neg₹${(r / 10000000).toStringAsFixed(r >= 100000000 ? 0 : 1)}Cr';
  if (r >= 100000) return '$neg₹${(r / 100000).toStringAsFixed(r >= 1000000 ? 0 : 1)}L';
  if (r >= 1000) return '$neg₹${(r / 1000).toStringAsFixed(r >= 10000 ? 0 : 1)}K';
  return '$neg₹${r.toStringAsFixed(0)}';
}

/// Formats the integer part of a typed amount with Indian grouping (12,34,567).
String groupDigits(String intPart) {
  if (intPart.isEmpty) return '0';
  final n = int.tryParse(intPart);
  return n == null ? intPart : _plain0.format(n);
}

/// "1234.5" -> 123450 paise. Returns 0 for empty/invalid input.
int parsePaise(String typed) {
  if (typed.isEmpty || typed == '.') return 0;
  final parts = typed.split('.');
  final whole = int.tryParse(parts[0].isEmpty ? '0' : parts[0]) ?? 0;
  var frac = parts.length > 1 ? parts[1] : '';
  frac = '${frac}00'.substring(0, 2);
  return whole * 100 + (int.tryParse(frac) ?? 0);
}

/// 123450 -> "1234.5" (inverse of [parsePaise], for editing an existing amount).
String paiseToTyped(int paise) {
  final whole = paise ~/ 100;
  final frac = paise % 100;
  if (frac == 0) return '$whole';
  final f = frac.toString().padLeft(2, '0');
  return '$whole.${f.endsWith('0') ? f.substring(0, 1) : f}';
}
