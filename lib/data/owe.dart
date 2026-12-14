// Hisaab - personal money ledger. (c) 2026 BlackWolf.

/// One person on the Owes me tab, with three separate amounts:
/// * [paise]: they owe you (you paid for them, or lent to them);
/// * [held]: their money sitting in your account, kept for them;
/// * [back]: money of theirs you used and will return.
///
/// It is a note beside the ledger, not ledger rows: the money itself shows up from your bank. Payments
/// marked "for someone" carry their part on the entry ([Entry.others]) so it never counts as yours.
class Owe {
  const Owe({
    required this.id,
    required this.name,
    required this.paise,
    required this.at,
    this.held = 0,
    this.back = 0,
    this.moves = const [],
    this.payees = const [],
  });

  final String id;
  final String name;
  final int paise;
  final int held;
  final int back;

  /// When it was first noted.
  final DateTime at;

  /// What changed it, oldest first (so a payment can be taken back out exactly).
  final List<OweMove> moves;

  /// How their payments look in bank SMS (a UPI ID, or "name:asha soni"), learned when you mark a
  /// payment for or from them. The next SMS to / from one of these asks about them directly.
  final List<String> payees;

  /// What you have of theirs in total (kept + to return).
  int get theirs => held + back;

  /// Part of [paise] that was counted as your own spending: noted by hand or read from a split
  /// app, not marked on a payment as "for someone". Paying that part back gives the money back to
  /// your month. Worked out from [moves], so voiding an entry puts it right by itself.
  int get counted {
    var c = 0, p = 0;
    for (final m in moves) {
      p = _pos(p + m.paise);
      c += m.gid == null ? m.paise : -m.refund;
      c = c < 0 ? 0 : (c > p ? p : c);
    }
    // Amounts from before moves were kept were typed by hand.
    final total = c + _pos(paise - p);
    return total > paise ? paise : total;
  }

  bool get empty => paise == 0 && held == 0 && back == 0;

  Owe copyWith({String? name, int? paise, int? held, int? back, List<OweMove>? moves, List<String>? payees}) => Owe(
    id: id,
    name: name ?? this.name,
    paise: paise ?? this.paise,
    held: held ?? this.held,
    back: back ?? this.back,
    at: at,
    moves: moves ?? this.moves,
    payees: payees ?? this.payees,
  );

  /// Adds one change; amounts never go below zero.
  Owe apply(OweMove m) => copyWith(
    paise: _pos(paise + m.paise),
    held: _pos(held + m.held),
    back: _pos(back + m.back),
    moves: [...moves, m],
  );

  static int _pos(int v) => v < 0 ? 0 : v;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'paise': paise,
    'at': at.millisecondsSinceEpoch,
    if (held != 0) 'held': held,
    if (back != 0) 'back': back,
    if (moves.isNotEmpty) 'moves': [for (final m in moves) m.toJson()],
    if (payees.isNotEmpty) 'payees': payees,
  };

  static Owe fromJson(Map<String, Object?> j) => Owe(
    id: j['id'] as String,
    name: j['name'] as String,
    paise: (j['paise'] as num).toInt(),
    held: (j['held'] as num? ?? 0).toInt(),
    back: (j['back'] as num? ?? 0).toInt(),
    at: DateTime.fromMillisecondsSinceEpoch((j['at'] as num).toInt()),
    moves: [for (final m in (j['moves'] as List? ?? const [])) OweMove.fromJson(Map<String, Object?>.from(m as Map))],
    payees: [for (final p in (j['payees'] as List? ?? const [])) p as String],
  );
}

/// One change to a person's amounts. Each number is added (negative takes away).
class OweMove {
  const OweMove({
    required this.at,
    required this.what,
    this.gid,
    this.paise = 0,
    this.held = 0,
    this.back = 0,
    this.refund = 0,
  });

  final DateTime at;

  /// Plain words for the history ("Paid for them · Blinkit").
  final String what;

  /// The ledger entry it came from, if any.
  final String? gid;
  final int paise, held, back;

  /// On a payback: the part that went back into your month, because you had counted it as your
  /// own spending ([Owe.counted]).
  final int refund;

  /// How much money this change was about (each amount moves one way only).
  int get size => paise.abs() + held.abs() + back.abs();

  Map<String, Object?> toJson() => {
    'at': at.millisecondsSinceEpoch,
    'what': what,
    if (gid != null) 'gid': gid,
    if (paise != 0) 'p': paise,
    if (held != 0) 'h': held,
    if (back != 0) 'b': back,
    if (refund != 0) 'r': refund,
  };

  static OweMove fromJson(Map<String, Object?> j) => OweMove(
    at: DateTime.fromMillisecondsSinceEpoch((j['at'] as num).toInt()),
    what: j['what'] as String? ?? '',
    gid: j['gid'] as String?,
    paise: (j['p'] as num? ?? 0).toInt(),
    held: (j['h'] as num? ?? 0).toInt(),
    back: (j['b'] as num? ?? 0).toInt(),
    refund: (j['r'] as num? ?? 0).toInt(),
  );
}

/// What money coming in from someone was.
enum OweIn {
  /// They paid back what they owed (any extra is kept as their money).
  back('Paying me back'),

  /// Their money, for you to keep for them.
  keep('Their money to keep'),

  /// You borrowed it and will return it.
  borrow('I borrowed it');

  const OweIn(this.label);
  final String label;
}
