// Hisaab - personal money ledger. (c) 2026 BlackWolf.

enum EntryKind {
  spent('Spent'),
  received('Received'),
  moved('Saved');

  const EntryKind(this.label);
  final String label;

  static EntryKind parse(String s) => EntryKind.values.firstWhere((k) => k.name == s, orElse: () => EntryKind.spent);
}

/// One revision of a ledger entry. Rows are never changed or deleted in the database:
/// an edit writes a new revision with the same [gid] and marks the old one not current;
/// "delete" writes a new revision with [voided] = true.
class Entry {
  const Entry({
    this.rowId,
    required this.gid,
    this.rev = 1,
    required this.kind,
    required this.paise,
    required this.title,
    required this.category,
    required this.method,
    required this.at,
    this.note = '',
    this.important = false,
    this.remindAt,
    this.voided = false,
    required this.createdAt,
    this.link,
    this.others = 0,
  });

  final int? rowId;
  final String gid;
  final int rev;
  final EntryKind kind;
  final int paise;
  final String title;
  final String category;
  final String method;
  final DateTime at;
  final String note;
  final bool important;
  final DateTime? remindAt;
  final bool voided;
  final DateTime createdAt;

  /// Id of the plan item (upcoming payment / goal) this entry pays or saves towards.
  final String? link;

  /// Part of [paise] that was not yours: paid for someone else (spent), or someone paying you back /
  /// giving you their money to keep (received). The Owes me tab keeps who it was. It never counts
  /// as your spending or income; the bank amount itself stays whole.
  final int others;

  /// Your own part: what counts in the month.
  int get mine => others >= paise ? 0 : paise - (others < 0 ? 0 : others);

  bool get edited => rev > 1;

  /// Signed effect on "money left": spent and moved-to-savings reduce it, received adds.
  int get signed => voided ? 0 : (kind == EntryKind.received ? mine : -mine);

  Entry copyWith({
    EntryKind? kind,
    int? paise,
    String? title,
    String? category,
    String? method,
    DateTime? at,
    String? note,
    bool? important,
    DateTime? remindAt,
    bool clearRemind = false,
    bool? voided,
    String? link,
    bool clearLink = false,
    int? others,
  }) {
    return Entry(
      rowId: rowId,
      gid: gid,
      rev: rev,
      kind: kind ?? this.kind,
      paise: paise ?? this.paise,
      title: title ?? this.title,
      category: category ?? this.category,
      method: method ?? this.method,
      at: at ?? this.at,
      note: note ?? this.note,
      important: important ?? this.important,
      remindAt: clearRemind ? null : (remindAt ?? this.remindAt),
      voided: voided ?? this.voided,
      createdAt: createdAt,
      link: clearLink ? null : (link ?? this.link),
      others: others ?? this.others,
    );
  }

  Map<String, Object?> toRow({required int rev, required DateTime createdAt}) => {
    'gid': gid,
    'rev': rev,
    'kind': kind.name,
    'paise': paise,
    'title': title,
    'category': category,
    'method': method,
    'at': at.millisecondsSinceEpoch,
    'note': note,
    'important': important ? 1 : 0,
    'remind_at': remindAt?.millisecondsSinceEpoch,
    'voided': voided ? 1 : 0,
    'created_at': createdAt.millisecondsSinceEpoch,
    'current': 1,
    'link_id': link,
    'others_paise': others,
  };

  static Entry fromRow(Map<String, Object?> r) => Entry(
    rowId: r['id'] as int,
    gid: r['gid'] as String,
    rev: r['rev'] as int,
    kind: EntryKind.parse(r['kind'] as String),
    paise: r['paise'] as int,
    title: r['title'] as String,
    category: r['category'] as String,
    method: r['method'] as String,
    at: DateTime.fromMillisecondsSinceEpoch(r['at'] as int),
    note: r['note'] as String,
    important: (r['important'] as int) == 1,
    remindAt: r['remind_at'] == null ? null : DateTime.fromMillisecondsSinceEpoch(r['remind_at'] as int),
    voided: (r['voided'] as int) == 1,
    createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
    link: r['link_id'] as String?,
    others: (r['others_paise'] as int?) ?? 0,
  );

  /// Human list of what changed between two revisions (for the history view).
  static List<String> diff(Entry a, Entry b, String Function(int) money) {
    final out = <String>[];
    if (a.voided != b.voided) out.add(b.voided ? 'Marked void' : 'Restored');
    if (a.paise != b.paise) out.add('Amount ${money(a.paise)} → ${money(b.paise)}');
    if (a.title != b.title) out.add('Name "${a.title}" → "${b.title}"');
    if (a.kind != b.kind) out.add('Type ${a.kind.label} → ${b.kind.label}');
    if (a.category != b.category) out.add('Category ${a.category} → ${b.category}');
    if (a.method != b.method) out.add('Paid via ${a.method} → ${b.method}');
    if (a.at != b.at) out.add('Date/time changed');
    if (a.note != b.note) out.add('Note changed');
    if (a.important != b.important) out.add(b.important ? 'Starred' : 'Unstarred');
    if (a.others != b.others) {
      out.add(b.others == 0 ? 'All yours again' : 'Not yours: ${money(b.others)}');
    }
    if (a.link != b.link) out.add(b.link == null ? 'Unlinked from plan' : 'Linked to a plan item');
    if (a.remindAt != b.remindAt) out.add(b.remindAt == null ? 'Reminder removed' : 'Reminder set');
    return out;
  }
}

class Profile {
  const Profile({
    this.name = '',
    this.monthlyPaise = 0,
    this.salaryDay = 1,
    this.onboarded = false,
    this.themeMode = 'system',
    this.since,
  });

  final String name;
  final int monthlyPaise;
  final int salaryDay;
  final bool onboarded;
  final String themeMode;

  /// Day the user started with Hisaab (periods before it are never "closed").
  final DateTime? since;

  Profile copyWith({
    String? name,
    int? monthlyPaise,
    int? salaryDay,
    bool? onboarded,
    String? themeMode,
    DateTime? since,
  }) => Profile(
    name: name ?? this.name,
    monthlyPaise: monthlyPaise ?? this.monthlyPaise,
    salaryDay: salaryDay ?? this.salaryDay,
    onboarded: onboarded ?? this.onboarded,
    themeMode: themeMode ?? this.themeMode,
    since: since ?? this.since,
  );

  Map<String, String> toKv() => {
    'profile.name': name,
    'profile.monthlyPaise': '$monthlyPaise',
    'profile.salaryDay': '$salaryDay',
    'profile.onboarded': onboarded ? '1' : '0',
    'profile.themeMode': themeMode,
    if (since != null) 'profile.since': '${since!.millisecondsSinceEpoch}',
  };

  static Profile fromKv(Map<String, String> kv) => Profile(
    name: kv['profile.name'] ?? '',
    monthlyPaise: int.tryParse(kv['profile.monthlyPaise'] ?? '') ?? 0,
    salaryDay: int.tryParse(kv['profile.salaryDay'] ?? '') ?? 1,
    onboarded: kv['profile.onboarded'] == '1',
    themeMode: kv['profile.themeMode'] ?? 'system',
    since: int.tryParse(kv['profile.since'] ?? '') == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(int.parse(kv['profile.since']!)),
  );
}
