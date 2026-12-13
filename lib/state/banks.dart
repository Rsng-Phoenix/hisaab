// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:convert';

import 'app_state.dart';

/// Real money in one bank account, as of [at]. Typed in once, then every bank SMS moves it; an SMS
/// that shows the balance ("AvlBal Rs 533.94") sets it to the bank's own figure.
class BankAccount {
  const BankAccount({required this.name, required this.paise, required this.at, this.digits, this.fromSms = false});

  /// Bank name as the SMS popup says it ("Bank of Baroda"), or what you typed for a bank with no SMS.
  final String name;

  /// Last digits of the account, once an SMS has shown them.
  final String? digits;
  final int paise;
  final DateTime at;

  /// The last figure came from the bank's own SMS (exact), not from adding up.
  final bool fromSms;

  String get label => digits == null ? name : '$name ··$digits';

  BankAccount copyWith({int? paise, DateTime? at, String? digits, bool? fromSms}) => BankAccount(
    name: name,
    paise: paise ?? this.paise,
    at: at ?? this.at,
    digits: digits ?? this.digits,
    fromSms: fromSms ?? this.fromSms,
  );

  Map<String, Object?> toJson() => {
    'name': name,
    'paise': paise,
    'at': at.millisecondsSinceEpoch,
    if (digits != null) 'digits': digits,
    if (fromSms) 'sms': true,
  };

  static BankAccount fromJson(Map<String, Object?> j) => BankAccount(
    name: j['name'] as String,
    paise: (j['paise'] as num).toInt(),
    at: DateTime.fromMillisecondsSinceEpoch((j['at'] as num).toInt()),
    digits: j['digits'] as String?,
    fromSms: j['sms'] == true,
  );
}

/// Bank balances: shown beside the budget, never mixed into it (the month counts salary and
/// entries only; 22 Nov 2026).
extension Banks on AppState {
  static const _key = 'banks';
  static const _ownKey = 'own.upi';

  List<BankAccount> get banks {
    final raw = setting(_key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      return [for (final x in jsonDecode(raw) as List) BankAccount.fromJson(Map<String, Object?>.from(x as Map))];
    } catch (_) {
      return const [];
    }
  }

  int get bankTotal => banks.fold(0, (a, b) => a + b.paise);

  /// Typed in: [name] has [paise] right now.
  Future<void> setBank(String name, int paise, {String? oldName}) async {
    final list = [...banks];
    final key = (oldName ?? name).trim().toLowerCase();
    final i = list.indexWhere((b) => b.name.toLowerCase() == key);
    final next = BankAccount(name: name.trim(), paise: paise, at: now(), digits: i >= 0 ? list[i].digits : null);
    if (i >= 0) {
      list[i] = next;
    } else {
      list.add(next);
    }
    await _write(list);
  }

  Future<void> removeBank(String name) => _write(banks.where((b) => b.name != name).toList());

  /// One bank SMS. With [balance] the account is set to it (and added if new); without it, a known
  /// account moves by [paise]. Older SMS than the last figure change nothing (already in it).
  Future<void> bankFromSms({
    required String bank,
    String? digits,
    required bool debit,
    required int paise,
    int? balance,
    required DateTime at,
  }) async {
    final list = [...banks];
    final same = [
      for (var i = 0; i < list.length; i++)
        if (list[i].name == bank) i,
    ];
    var i = -1;
    if (digits != null) i = same.where((j) => list[j].digits == digits).firstOrNull ?? -1;
    if (i < 0) i = same.where((j) => list[j].digits == null || digits == null).firstOrNull ?? -1;
    if (i < 0) {
      if (balance == null) return; // an account you never set up: nothing to move
      list.add(BankAccount(name: bank, digits: digits, paise: balance, at: at, fromSms: true));
    } else {
      final a = list[i];
      if (!at.isAfter(a.at)) return;
      list[i] = balance != null
          ? a.copyWith(paise: balance, at: at, digits: digits, fromSms: true)
          : a.copyWith(paise: a.paise + (debit ? -paise : paise), at: at, digits: digits, fromSms: false);
    }
    await _write(list);
  }

  // ---------------- your own UPI IDs ----------------

  /// UPI IDs that are your own accounts (money sent there is not spending).
  List<String> get ownUpi {
    final raw = setting(_ownKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      return (jsonDecode(raw) as List).cast<String>();
    } catch (_) {
      return const [];
    }
  }

  bool isOwnUpi(String? id) => id != null && ownUpi.contains(id.trim().toLowerCase());

  Future<void> setOwnUpi(String id, bool own) {
    final next = {...ownUpi};
    own ? next.add(id.trim().toLowerCase()) : next.remove(id.trim().toLowerCase());
    return setSetting(_ownKey, jsonEncode(next.toList()..sort()));
  }

  Future<void> _write(List<BankAccount> list) => setSetting(_key, jsonEncode([for (final b in list) b.toJson()]));
}
