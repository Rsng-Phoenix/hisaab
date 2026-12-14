// Hisaab - personal money ledger. (c) 2026 BlackWolf.

/// Id used for "you" in bills, payments and balances.
const me = 'me';

/// Someone you split with or keep money for. You are not a [Person]; you are [me].
class Person {
  const Person({required this.id, required this.name, required this.at, this.payees = const []});

  final String id;
  final String name;
  final DateTime at;

  /// How their payments look in bank SMS (a UPI ID, or "name:asha soni"), learned when you mark a
  /// payment for or from them. The next SMS to / from one of these asks about them directly.
  final List<String> payees;

  String get initial => name.trim().isEmpty ? '?' : name.trim().substring(0, 1).toUpperCase();

  Person copyWith({String? name, List<String>? payees}) =>
      Person(id: id, name: name ?? this.name, at: at, payees: payees ?? this.payees);

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'at': at.millisecondsSinceEpoch,
    if (payees.isNotEmpty) 'payees': payees,
  };

  static Person fromJson(Map<String, Object?> j) => Person(
    id: j['id'] as String,
    name: j['name'] as String,
    at: _date(j['at']),
    payees: [for (final p in (j['payees'] as List? ?? const [])) p as String],
  );
}

/// A set of people you share bills with (a flat, a trip). [members] includes [me].
class Group {
  const Group({required this.id, required this.name, required this.members, required this.at});

  final String id;
  final String name;
  final List<String> members;
  final DateTime at;

  Group copyWith({String? name, List<String>? members}) =>
      Group(id: id, name: name ?? this.name, members: members ?? this.members, at: at);

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'members': members, 'at': at.millisecondsSinceEpoch};

  static Group fromJson(Map<String, Object?> j) => Group(
    id: j['id'] as String,
    name: j['name'] as String,
    members: [for (final m in j['members'] as List) m as String],
    at: _date(j['at']),
  );
}

/// How a bill was divided, kept so it can be edited the same way.
enum SplitMode {
  /// Exact rupees per person.
  amount,

  /// Parts per person (2 parts = twice as much as 1 part).
  share,

  /// Percent per person, adding up to 100.
  percent,
}

/// One bill: [payer] paid [paise]; [shares] is what each person's part was (adds up to [paise]).
class Bill {
  const Bill({
    required this.id,
    required this.at,
    required this.title,
    required this.paise,
    required this.payer,
    required this.shares,
    this.group,
    this.mode = SplitMode.amount,
    this.weights = const {},
    this.entry,
    this.counted = false,
    this.deleted = false,
    this.note = '',
  });

  final String id;
  final String? group;
  final DateTime at;
  final String title;
  final int paise;
  final String payer;
  final Map<String, int> shares;
  final SplitMode mode;

  /// Parts ([SplitMode.share]) or percent x 100 ([SplitMode.percent]) per person, as typed.
  final Map<String, int> weights;

  /// Your ledger entry for this bill, when you paid it from your bank.
  final String? entry;

  /// You paid it and the whole amount counted as your spending (typed by hand, imported, or noted
  /// before this app knew). When they pay you back, that part comes back to your month.
  final bool counted;

  final bool deleted;
  final String note;

  int shareOf(String who) => shares[who] ?? 0;

  Bill copyWith({
    String? title,
    int? paise,
    String? payer,
    Map<String, int>? shares,
    SplitMode? mode,
    Map<String, int>? weights,
    DateTime? at,
    String? entry,
    bool? counted,
    bool? deleted,
    String? note,
  }) => Bill(
    id: id,
    group: group,
    at: at ?? this.at,
    title: title ?? this.title,
    paise: paise ?? this.paise,
    payer: payer ?? this.payer,
    shares: shares ?? this.shares,
    mode: mode ?? this.mode,
    weights: weights ?? this.weights,
    entry: entry ?? this.entry,
    counted: counted ?? this.counted,
    deleted: deleted ?? this.deleted,
    note: note ?? this.note,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    if (group != null) 'g': group,
    'at': at.millisecondsSinceEpoch,
    't': title,
    'p': paise,
    'by': payer,
    's': shares,
    if (mode != SplitMode.amount) 'm': mode.name,
    if (weights.isNotEmpty) 'w': weights,
    if (entry != null) 'e': entry,
    if (counted) 'c': 1,
    if (deleted) 'x': 1,
    if (note.isNotEmpty) 'n': note,
  };

  static Bill fromJson(Map<String, Object?> j) => Bill(
    id: j['id'] as String,
    group: j['g'] as String?,
    at: _date(j['at']),
    title: j['t'] as String? ?? '',
    paise: (j['p'] as num).toInt(),
    payer: j['by'] as String,
    shares: _ints(j['s']),
    mode: SplitMode.values.asNameMap()[j['m']] ?? SplitMode.amount,
    weights: _ints(j['w']),
    entry: j['e'] as String?,
    counted: j['c'] == 1,
    deleted: j['x'] == 1,
    note: j['n'] as String? ?? '',
  );
}

/// What a payment between two people was.
enum PayKind {
  /// Settling up: paying back what was owed for bills (or a payback of money you lent).
  settle('Settling up'),

  /// Their money, given to you to keep for them.
  keep('Their money to keep'),

  /// A loan: the receiver will return it.
  loan('A loan'),

  /// Returning money kept or borrowed.
  giveBack('Giving their money back');

  const PayKind(this.label);
  final String label;
}

/// How the money moved.
enum PayVia {
  upi('UPI'),
  cash('Cash'),

  /// Not seen moving: just marked as paid (like PhonePe's "Marked as received").
  marked('Marked as paid');

  const PayVia(this.label);
  final String label;
}

/// Money from one person to another: [from] gave [to] [paise].
class Pay {
  const Pay({
    required this.id,
    required this.at,
    required this.from,
    required this.to,
    required this.paise,
    this.group,
    this.kind = PayKind.settle,
    this.via = PayVia.upi,
    this.entry,
    this.refund = 0,
    this.deleted = false,
    this.note = '',
  });

  final String id;
  final String? group;
  final DateTime at;
  final String from;
  final String to;
  final int paise;
  final PayKind kind;
  final PayVia via;

  /// Your ledger entry for it, when the money moved through your bank.
  final String? entry;

  /// On a payback to you: the part that went back into your month, because the bill had counted
  /// in full as your spending ([Bill.counted]).
  final int refund;

  final bool deleted;
  final String note;

  Pay copyWith({
    int? paise,
    String? from,
    String? to,
    PayKind? kind,
    PayVia? via,
    DateTime? at,
    String? entry,
    int? refund,
    bool? deleted,
    String? note,
  }) => Pay(
    id: id,
    group: group,
    at: at ?? this.at,
    from: from ?? this.from,
    to: to ?? this.to,
    paise: paise ?? this.paise,
    kind: kind ?? this.kind,
    via: via ?? this.via,
    entry: entry ?? this.entry,
    refund: refund ?? this.refund,
    deleted: deleted ?? this.deleted,
    note: note ?? this.note,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    if (group != null) 'g': group,
    'at': at.millisecondsSinceEpoch,
    'f': from,
    'to': to,
    'p': paise,
    if (kind != PayKind.settle) 'k': kind.name,
    if (via != PayVia.upi) 'v': via.name,
    if (entry != null) 'e': entry,
    if (refund != 0) 'r': refund,
    if (deleted) 'x': 1,
    if (note.isNotEmpty) 'n': note,
  };

  static Pay fromJson(Map<String, Object?> j) => Pay(
    id: j['id'] as String,
    group: j['g'] as String?,
    at: _date(j['at']),
    from: j['f'] as String,
    to: j['to'] as String,
    paise: (j['p'] as num).toInt(),
    kind: PayKind.values.asNameMap()[j['k']] ?? PayKind.settle,
    via: PayVia.values.asNameMap()[j['v']] ?? PayVia.upi,
    entry: j['e'] as String?,
    refund: (j['r'] as num? ?? 0).toInt(),
    deleted: j['x'] == 1,
    note: j['n'] as String? ?? '',
  );
}

/// Everything split-related, saved as one setting. Items are never removed, only marked deleted,
/// so history stays complete.
class SplitBook {
  const SplitBook({this.people = const [], this.groups = const [], this.bills = const [], this.pays = const []});

  final List<Person> people;
  final List<Group> groups;
  final List<Bill> bills;
  final List<Pay> pays;

  static const empty = SplitBook();

  SplitBook copyWith({List<Person>? people, List<Group>? groups, List<Bill>? bills, List<Pay>? pays}) => SplitBook(
    people: people ?? this.people,
    groups: groups ?? this.groups,
    bills: bills ?? this.bills,
    pays: pays ?? this.pays,
  );

  Iterable<Bill> get liveBills => bills.where((b) => !b.deleted);
  Iterable<Pay> get livePays => pays.where((p) => !p.deleted);

  Map<String, Object?> toJson() => {
    'v': 1,
    'people': [for (final x in people) x.toJson()],
    'groups': [for (final x in groups) x.toJson()],
    'bills': [for (final x in bills) x.toJson()],
    'pays': [for (final x in pays) x.toJson()],
  };

  static SplitBook fromJson(Map<String, Object?> j) {
    List<T> list<T>(String k, T Function(Map<String, Object?>) f) => [
      for (final x in (j[k] as List? ?? const [])) f(Map<String, Object?>.from(x as Map)),
    ];
    return SplitBook(
      people: list('people', Person.fromJson),
      groups: list('groups', Group.fromJson),
      bills: list('bills', Bill.fromJson),
      pays: list('pays', Pay.fromJson),
    );
  }
}

DateTime _date(Object? ms) => DateTime.fromMillisecondsSinceEpoch((ms as num).toInt());

Map<String, int> _ints(Object? m) => {
  for (final e in (m as Map? ?? const {}).entries) e.key as String: (e.value as num).toInt(),
};
