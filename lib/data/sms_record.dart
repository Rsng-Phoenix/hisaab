// Hisaab - personal money ledger. (c) 2026 BlackWolf.

/// What happened to one bank SMS. Stored so the same payment is never counted twice,
/// even when the bank resends it or a second bank texts about the same transfer.
enum SmsStatus {
  /// Added to the ledger as [SmsRecord.entryGid].
  added,

  /// One leg of a transfer between your own accounts: not spending, not income.
  self,

  /// From a sender Hisaab doesn't know yet; waiting in Settings > Bank SMS.
  review,

  /// You said it isn't yours / not a payment.
  ignored;

  static SmsStatus parse(String s) => SmsStatus.values.firstWhere((x) => x.name == s, orElse: () => SmsStatus.ignored);
}

class SmsRecord {
  const SmsRecord({
    required this.key,
    this.ref,
    required this.sender,
    required this.debit,
    required this.paise,
    required this.at,
    required this.status,
    this.entryGid,
    this.body,
    required this.createdAt,
  });

  /// Unique per SMS meaning: "REF|debit" / "REF|credit", or a hash of the text when there is no ref.
  final String key;
  final String? ref;

  /// Sender code ("BOBSMS").
  final String sender;
  final bool debit;
  final int paise;

  /// When the SMS arrived.
  final DateTime at;
  final SmsStatus status;
  final String? entryGid;

  /// The SMS text, kept only while it waits for review (so it can be shown); null otherwise.
  final String? body;
  final DateTime createdAt;

  SmsRecord copyWith({SmsStatus? status, String? entryGid, bool clearBody = false}) => SmsRecord(
    key: key,
    ref: ref,
    sender: sender,
    debit: debit,
    paise: paise,
    at: at,
    status: status ?? this.status,
    entryGid: entryGid ?? this.entryGid,
    body: clearBody ? null : body,
    createdAt: createdAt,
  );

  Map<String, Object?> toRow() => {
    'key': key,
    'ref': ref,
    'sender': sender,
    'direction': debit ? 'debit' : 'credit',
    'paise': paise,
    'at': at.millisecondsSinceEpoch,
    'status': status.name,
    'entry_gid': entryGid,
    'body': body,
    'created_at': createdAt.millisecondsSinceEpoch,
  };

  static SmsRecord fromRow(Map<String, Object?> r) => SmsRecord(
    key: r['key'] as String,
    ref: r['ref'] as String?,
    sender: r['sender'] as String,
    debit: r['direction'] == 'debit',
    paise: r['paise'] as int,
    at: DateTime.fromMillisecondsSinceEpoch(r['at'] as int),
    status: SmsStatus.parse(r['status'] as String),
    entryGid: r['entry_gid'] as String?,
    body: r['body'] as String?,
    createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
  );
}
