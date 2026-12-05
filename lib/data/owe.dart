// Hisaab - personal money ledger. (c) 2026 BlackWolf.

/// "Anuj owes me ₹1,200": a note to remember, nothing more. It never touches the budget or the
/// ledger (the money itself shows up from your bank when you pay and when they pay back).
class Owe {
  const Owe({required this.id, required this.name, required this.paise, required this.at});

  final String id;
  final String name;
  final int paise;

  /// When it was noted.
  final DateTime at;

  Owe copyWith({String? name, int? paise}) => Owe(id: id, name: name ?? this.name, paise: paise ?? this.paise, at: at);

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'paise': paise, 'at': at.millisecondsSinceEpoch};

  static Owe fromJson(Map<String, Object?> j) => Owe(
    id: j['id'] as String,
    name: j['name'] as String,
    paise: (j['paise'] as num).toInt(),
    at: DateTime.fromMillisecondsSinceEpoch((j['at'] as num).toInt()),
  );
}
