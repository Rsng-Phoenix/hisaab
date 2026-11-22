// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:convert';
import 'dart:typed_data';

/// Id used for "you" in splits and balances.
const me = 'me';

class Person {
  const Person({
    required this.id,
    required this.name,
    this.phone = '',
    this.upi = '',
    required this.color,
    this.archived = false,
    required this.createdAt,
    this.kind = 'person',
    this.photo,
  });

  final String id;
  final String name;
  final String phone;
  final String upi;
  final int color;
  final bool archived;
  final DateTime createdAt;

  /// 'person', or 'company' for an employer that reimburses what you pay on its behalf.
  final String kind;
  bool get isCompany => kind == 'company';

  /// Small JPEG (about 320 px, ~20 KB) so you can spot people at a glance. Kept inside the ledger file,
  /// so backups carry it.
  final Uint8List? photo;

  String get initial => name.trim().isEmpty ? '?' : name.trim().characters1.toUpperCase();

  Person copyWith({
    String? name,
    String? phone,
    String? upi,
    int? color,
    bool? archived,
    String? kind,
    Uint8List? photo,
    bool clearPhoto = false,
  }) => Person(
    id: id,
    name: name ?? this.name,
    phone: phone ?? this.phone,
    upi: upi ?? this.upi,
    color: color ?? this.color,
    archived: archived ?? this.archived,
    createdAt: createdAt,
    kind: kind ?? this.kind,
    photo: clearPhoto ? null : (photo ?? this.photo),
  );

  Map<String, Object?> toRow() => {
    'id': id,
    'name': name,
    'phone': phone,
    'upi': upi,
    'color': color,
    'archived': archived ? 1 : 0,
    'created_at': createdAt.millisecondsSinceEpoch,
    'kind': kind,
    'photo': photo,
  };

  static Person fromRow(Map<String, Object?> r) => Person(
    id: r['id'] as String,
    name: r['name'] as String,
    phone: r['phone'] as String,
    upi: r['upi'] as String,
    color: r['color'] as int,
    archived: (r['archived'] as int) == 1,
    createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
    kind: (r['kind'] as String?) ?? 'person',
    photo: r['photo'] as Uint8List?,
  );
}

extension on String {
  /// First user-visible character (handles emoji / Devanagari better than [0]).
  String get characters1 => runes.isEmpty ? '' : String.fromCharCode(runes.first);
}

/// A group (flat, trip, office lunch). You are always a member; [members] are the other people.
class Group {
  const Group({
    required this.id,
    required this.name,
    required this.icon,
    required this.color,
    required this.members,
    this.archived = false,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String icon;
  final int color;
  final List<String> members;
  final bool archived;
  final DateTime createdAt;

  List<String> get everyone => [me, ...members];

  Group copyWith({String? name, String? icon, int? color, List<String>? members, bool? archived}) => Group(
    id: id,
    name: name ?? this.name,
    icon: icon ?? this.icon,
    color: color ?? this.color,
    members: members ?? this.members,
    archived: archived ?? this.archived,
    createdAt: createdAt,
  );

  Map<String, Object?> toRow() => {
    'id': id,
    'name': name,
    'icon': icon,
    'color': color,
    'members': jsonEncode(members),
    'archived': archived ? 1 : 0,
    'created_at': createdAt.millisecondsSinceEpoch,
  };

  static Group fromRow(Map<String, Object?> r) => Group(
    id: r['id'] as String,
    name: r['name'] as String,
    icon: r['icon'] as String,
    color: r['color'] as int,
    members: (jsonDecode(r['members'] as String) as List<dynamic>).cast<String>(),
    archived: (r['archived'] as int) == 1,
    createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
  );
}

enum DealKind {
  /// Shared expense, a loan, money borrowed: [payer] paid [total]; each person in [shares] owes their part.
  split,

  /// Paying someone back: [payer] gave money to the one person in [shares].
  settle,
}

enum SplitMode { equal, exact, percent, shares }

/// Money between people. Same append-only rules as ledger entries (gid + rev, never deleted).
///
/// One formula covers everything: every participant in [shares] (other than the payer) owes the payer
/// their share. A loan is payer = me, shares = {friend: amount}. Borrowing is payer = friend,
/// shares = {me: amount}. A settlement from X to Y is payer = X, shares = {Y: amount}.
class Deal {
  const Deal({
    this.rowId,
    required this.gid,
    this.rev = 1,
    this.kind = DealKind.split,
    required this.title,
    required this.total,
    required this.payer,
    required this.shares,
    this.mode = SplitMode.equal,
    this.groupId,
    required this.at,
    this.note = '',
    this.category = 'Other',
    this.voided = false,
    required this.createdAt,
  });

  final int? rowId;
  final String gid;
  final int rev;
  final DealKind kind;
  final String title;
  final int total;
  final String payer;
  final Map<String, int> shares;
  final SplitMode mode;
  final String? groupId;
  final DateTime at;
  final String note;
  final String category;
  final bool voided;
  final DateTime createdAt;

  int shareOf(String who) => shares[who] ?? 0;
  bool involves(String who) => payer == who || shares.containsKey(who);
  bool get involvesMe => involves(me);

  /// How this deal changes what others owe *you* (positive = they owe you more).
  int get myDelta {
    if (voided) return 0;
    if (payer == me) return total - shareOf(me);
    return -shareOf(me);
  }

  /// What [who] owes [to] because of this deal (0 if nothing).
  int owes(String who, String to) => (!voided && payer == to && who != to) ? shareOf(who) : 0;

  Deal copyWith({
    DealKind? kind,
    String? title,
    int? total,
    String? payer,
    Map<String, int>? shares,
    SplitMode? mode,
    String? groupId,
    bool clearGroup = false,
    DateTime? at,
    String? note,
    String? category,
    bool? voided,
  }) => Deal(
    rowId: rowId,
    gid: gid,
    rev: rev,
    kind: kind ?? this.kind,
    title: title ?? this.title,
    total: total ?? this.total,
    payer: payer ?? this.payer,
    shares: shares ?? this.shares,
    mode: mode ?? this.mode,
    groupId: clearGroup ? null : (groupId ?? this.groupId),
    at: at ?? this.at,
    note: note ?? this.note,
    category: category ?? this.category,
    voided: voided ?? this.voided,
    createdAt: createdAt,
  );

  Map<String, Object?> toRow({required int rev, required DateTime createdAt}) => {
    'gid': gid,
    'rev': rev,
    'kind': kind.name,
    'title': title,
    'total': total,
    'payer': payer,
    'shares': jsonEncode(shares),
    'mode': mode.name,
    'group_id': groupId,
    'at': at.millisecondsSinceEpoch,
    'note': note,
    'category': category,
    'voided': voided ? 1 : 0,
    'created_at': createdAt.millisecondsSinceEpoch,
    'current': 1,
  };

  static Deal fromRow(Map<String, Object?> r) => Deal(
    rowId: r['id'] as int,
    gid: r['gid'] as String,
    rev: r['rev'] as int,
    kind: (r['kind'] as String) == 'settle' ? DealKind.settle : DealKind.split,
    title: r['title'] as String,
    total: r['total'] as int,
    payer: r['payer'] as String,
    shares: (jsonDecode(r['shares'] as String) as Map<String, dynamic>).map((k, v) => MapEntry(k, v as int)),
    mode: SplitMode.values.firstWhere((m) => m.name == r['mode'], orElse: () => SplitMode.equal),
    groupId: r['group_id'] as String?,
    at: DateTime.fromMillisecondsSinceEpoch(r['at'] as int),
    note: r['note'] as String,
    category: r['category'] as String,
    voided: (r['voided'] as int) == 1,
    createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
  );
}

/// The "who's in and how" part of a split, chosen in the split editor.
class SplitConfig {
  const SplitConfig({
    required this.payer,
    required this.people,
    this.mode = SplitMode.equal,
    this.values = const {},
    this.groupId,
  });

  /// Who paid ('me' or a person id).
  final String payer;

  /// Everyone sharing the cost (may include 'me').
  final List<String> people;
  final SplitMode mode;

  /// Exact paise / percent x100 / share units per person, depending on [mode].
  final Map<String, int> values;
  final String? groupId;

  SplitConfig copyWith({
    String? payer,
    List<String>? people,
    SplitMode? mode,
    Map<String, int>? values,
    String? groupId,
    bool clearGroup = false,
  }) => SplitConfig(
    payer: payer ?? this.payer,
    people: people ?? this.people,
    mode: mode ?? this.mode,
    values: values ?? this.values,
    groupId: clearGroup ? null : (groupId ?? this.groupId),
  );
}
