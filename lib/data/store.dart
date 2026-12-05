// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'models.dart';
import 'people_models.dart';
import 'plan_models.dart';
import 'sms_record.dart';

/// Storage behind the app. The ledger is append-only: see [Entry].
abstract class LedgerStore {
  Future<List<Entry>> currentEntries();
  Future<List<Entry>> history(String gid);
  Future<Entry> add(Entry e);
  Future<Entry> revise(Entry e);
  Future<Map<String, String>> readKv();
  Future<void> writeKv(Map<String, String> values);
  Future<List<PlanItem>> plans();
  Future<void> savePlan(PlanItem item);
  Future<List<PeriodClose>> closes();
  Future<void> addClose(PeriodClose c);
  Future<List<Person>> people();
  Future<void> savePerson(Person p);
  Future<List<Group>> groups();
  Future<void> saveGroup(Group g);
  Future<List<Deal>> currentDeals();
  Future<List<Deal>> dealHistory(String gid);
  Future<Deal> addDeal(Deal d);
  Future<Deal> reviseDeal(Deal d);

  /// Bank SMS already handled (see [SmsRecord]). Filter by [ref], [key] or [status].
  Future<List<SmsRecord>> smsRecords({String? ref, String? key, SmsStatus? status});

  /// Adds the record, or updates the one with the same key.
  Future<void> saveSms(SmsRecord r);

  /// Writes a complete, consistent copy of the database to [path] (backups). False if not supported.
  Future<bool> snapshotTo(String path);
}

String newGid() {
  final r = Random.secure();
  final rand = List.generate(6, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  return '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-$rand';
}

/// SQLite store. Data-safety rules:
/// * schema changes only ever ADD tables/columns; nothing is dropped or rewritten;
/// * before any schema upgrade the whole database file is copied to `databases/safety/`;
/// * triggers make the database itself refuse to delete ledger rows or change their contents.
class SqlLedgerStore implements LedgerStore {
  SqlLedgerStore._(this._db);
  final Database _db;

  static const schemaVersion = 7;
  static const fileName = 'hisaab.db';

  static Future<SqlLedgerStore> open() async {
    final dir = await getDatabasesPath();
    final path = p.join(dir, fileName);
    await _safetyCopyIfUpgrading(path, dir);
    final db = await openDatabase(
      path,
      version: schemaVersion,
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, v) async => _migrate(db, 0, v),
      onUpgrade: (db, from, to) async => _migrate(db, from, to),
      onDowngrade: (db, from, to) async {
        // An older app build must never wipe newer data. Refuse instead.
        throw StateError('Database is from a newer Hisaab ($from > $to). Install the newer app.');
      },
    );
    return SqlLedgerStore._(db);
  }

  static Future<void> _safetyCopyIfUpgrading(String path, String dir) async {
    final f = File(path);
    if (!await f.exists()) return;
    final probe = await openReadOnlyDatabase(path);
    final v = await probe.getVersion();
    await probe.close();
    if (v >= schemaVersion) return;
    final safety = Directory(p.join(dir, 'safety'));
    await safety.create(recursive: true);
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
    await f.copy(p.join(safety.path, 'hisaab-v$v-$stamp.db'));
  }

  static Future<void> _migrate(Database db, int from, int to) async {
    if (from < 1) {
      await db.execute('''
        CREATE TABLE entries(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          gid TEXT NOT NULL,
          rev INTEGER NOT NULL,
          kind TEXT NOT NULL,
          paise INTEGER NOT NULL,
          title TEXT NOT NULL,
          category TEXT NOT NULL,
          method TEXT NOT NULL,
          at INTEGER NOT NULL,
          note TEXT NOT NULL DEFAULT '',
          important INTEGER NOT NULL DEFAULT 0,
          remind_at INTEGER,
          voided INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL,
          current INTEGER NOT NULL DEFAULT 1,
          UNIQUE(gid, rev)
        )''');
      await db.execute('CREATE INDEX entries_current_at ON entries(current, at)');
      await db.execute('CREATE TABLE kv(key TEXT PRIMARY KEY, value TEXT NOT NULL)');
      await db.execute('''
        CREATE TRIGGER entries_no_delete BEFORE DELETE ON entries
        BEGIN SELECT RAISE(ABORT, 'Hisaab ledger is append-only'); END''');
      // The only change allowed on an existing row is current 1 -> 0 (it was superseded by a newer revision).
      await db.execute('''
        CREATE TRIGGER entries_immutable BEFORE UPDATE ON entries
        WHEN NOT (OLD.current = 1 AND NEW.current = 0
          AND NEW.id = OLD.id AND NEW.gid = OLD.gid AND NEW.rev = OLD.rev AND NEW.kind = OLD.kind
          AND NEW.paise = OLD.paise AND NEW.title = OLD.title AND NEW.category = OLD.category
          AND NEW.method = OLD.method AND NEW.at = OLD.at AND NEW.note = OLD.note
          AND NEW.important = OLD.important AND NEW.remind_at IS OLD.remind_at
          AND NEW.voided = OLD.voided AND NEW.created_at = OLD.created_at)
        BEGIN SELECT RAISE(ABORT, 'Hisaab ledger rows cannot be changed'); END''');
    }
    if (from < 2) {
      // v2 (Plan update): link entries to plan items, plan items, closed periods. Additive only.
      await db.execute('ALTER TABLE entries ADD COLUMN link_id TEXT');
      await db.execute('DROP TRIGGER IF EXISTS entries_immutable');
      await db.execute(_immutableTrigger);
      await db.execute('''
        CREATE TABLE plans(
          id TEXT PRIMARY KEY,
          type TEXT NOT NULL,
          name TEXT NOT NULL,
          icon TEXT NOT NULL,
          color INTEGER NOT NULL,
          paise INTEGER NOT NULL,
          cycle_months INTEGER NOT NULL,
          next_due INTEGER NOT NULL,
          spread INTEGER NOT NULL,
          category TEXT NOT NULL,
          archived INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL,
          note TEXT NOT NULL DEFAULT ''
        )''');
      // Plan items can be edited or archived, never deleted.
      await db.execute('''
        CREATE TRIGGER plans_no_delete BEFORE DELETE ON plans
        BEGIN SELECT RAISE(ABORT, 'Archive plan items instead of deleting'); END''');
      await db.execute('''
        CREATE TABLE period_closes(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          start_at INTEGER NOT NULL,
          end_at INTEGER NOT NULL,
          closed_at INTEGER NOT NULL,
          income INTEGER NOT NULL,
          spent INTEGER NOT NULL,
          saved INTEGER NOT NULL,
          left_over INTEGER NOT NULL,
          action TEXT NOT NULL
        )''');
      await db.execute('''
        CREATE TRIGGER period_closes_locked BEFORE UPDATE ON period_closes
        BEGIN SELECT RAISE(ABORT, 'Closed periods are final'); END''');
      await db.execute('''
        CREATE TRIGGER period_closes_no_delete BEFORE DELETE ON period_closes
        BEGIN SELECT RAISE(ABORT, 'Closed periods are final'); END''');
    }
    if (from < 3) {
      // v3 (People update): people, groups, deals between people. Additive only.
      await db.execute('''
        CREATE TABLE people(
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          phone TEXT NOT NULL DEFAULT '',
          upi TEXT NOT NULL DEFAULT '',
          color INTEGER NOT NULL,
          archived INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL
        )''');
      await db.execute('''
        CREATE TABLE people_groups(
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          icon TEXT NOT NULL,
          color INTEGER NOT NULL,
          members TEXT NOT NULL,
          archived INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL
        )''');
      for (final t in ['people', 'people_groups']) {
        await db.execute('''
          CREATE TRIGGER ${t}_no_delete BEFORE DELETE ON $t
          BEGIN SELECT RAISE(ABORT, 'Archive instead of deleting'); END''');
      }
      await db.execute('''
        CREATE TABLE deals(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          gid TEXT NOT NULL,
          rev INTEGER NOT NULL,
          kind TEXT NOT NULL,
          title TEXT NOT NULL,
          total INTEGER NOT NULL,
          payer TEXT NOT NULL,
          shares TEXT NOT NULL,
          mode TEXT NOT NULL,
          group_id TEXT,
          at INTEGER NOT NULL,
          note TEXT NOT NULL DEFAULT '',
          category TEXT NOT NULL DEFAULT 'Other',
          voided INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL,
          current INTEGER NOT NULL DEFAULT 1,
          UNIQUE(gid, rev)
        )''');
      await db.execute('CREATE INDEX deals_current_at ON deals(current, at)');
      await db.execute('''
        CREATE TRIGGER deals_no_delete BEFORE DELETE ON deals
        BEGIN SELECT RAISE(ABORT, 'Hisaab ledger is append-only'); END''');
      await db.execute('''
        CREATE TRIGGER deals_immutable BEFORE UPDATE ON deals
        WHEN NOT (OLD.current = 1 AND NEW.current = 0
          AND NEW.id = OLD.id AND NEW.gid = OLD.gid AND NEW.rev = OLD.rev AND NEW.kind = OLD.kind
          AND NEW.title = OLD.title AND NEW.total = OLD.total AND NEW.payer = OLD.payer
          AND NEW.shares = OLD.shares AND NEW.mode = OLD.mode AND NEW.group_id IS OLD.group_id
          AND NEW.at = OLD.at AND NEW.note = OLD.note AND NEW.category = OLD.category
          AND NEW.voided = OLD.voided AND NEW.created_at = OLD.created_at)
        BEGIN SELECT RAISE(ABORT, 'Hisaab ledger rows cannot be changed'); END''');
    }
    if (from < 4) {
      // v4: shared bills, non-renewing plans, deposits, companies (reimbursements), share-of-deal link.
      await db.execute("ALTER TABLE plans ADD COLUMN split_with TEXT NOT NULL DEFAULT '[]'");
      await db.execute('ALTER TABLE plans ADD COLUMN split_group TEXT');
      await db.execute('ALTER TABLE plans ADD COLUMN renews INTEGER NOT NULL DEFAULT 1');
      await db.execute('ALTER TABLE plans ADD COLUMN keep INTEGER NOT NULL DEFAULT 0');
      await db.execute("ALTER TABLE people ADD COLUMN kind TEXT NOT NULL DEFAULT 'person'");
      await db.execute('ALTER TABLE entries ADD COLUMN deal_id TEXT');
      await db.execute('DROP TRIGGER IF EXISTS entries_immutable');
      await db.execute(_immutableTrigger);
    }
    if (from < 5) {
      // v5: a small photo per person. Additive only.
      await db.execute('ALTER TABLE people ADD COLUMN photo BLOB');
    }
    if (from < 6) {
      // v6: per-bill reminder (null = follow Settings). Additive only.
      await db.execute('ALTER TABLE plans ADD COLUMN remind INTEGER');
    }
    if (from < 7) {
      // v7: bank SMS already counted, so a payment is never added twice. Additive only.
      await db.execute('''
        CREATE TABLE sms_seen(
          key TEXT PRIMARY KEY,
          ref TEXT,
          sender TEXT NOT NULL,
          direction TEXT NOT NULL,
          paise INTEGER NOT NULL,
          at INTEGER NOT NULL,
          status TEXT NOT NULL,
          entry_gid TEXT,
          body TEXT,
          created_at INTEGER NOT NULL
        )''');
      await db.execute('CREATE INDEX sms_seen_ref ON sms_seen(ref)');
      await db.execute('CREATE INDEX sms_seen_status ON sms_seen(status)');
    }
    // Future versions: `if (from < 8) { ... }` - additive only.
  }

  /// Ledger rows: the only change allowed is current 1 -> 0 (superseded by a newer revision).
  static const _immutableTrigger = '''
        CREATE TRIGGER entries_immutable BEFORE UPDATE ON entries
        WHEN NOT (OLD.current = 1 AND NEW.current = 0
          AND NEW.id = OLD.id AND NEW.gid = OLD.gid AND NEW.rev = OLD.rev AND NEW.kind = OLD.kind
          AND NEW.paise = OLD.paise AND NEW.title = OLD.title AND NEW.category = OLD.category
          AND NEW.method = OLD.method AND NEW.at = OLD.at AND NEW.note = OLD.note
          AND NEW.important = OLD.important AND NEW.remind_at IS OLD.remind_at
          AND NEW.voided = OLD.voided AND NEW.created_at = OLD.created_at
          AND NEW.link_id IS OLD.link_id AND NEW.deal_id IS OLD.deal_id)
        BEGIN SELECT RAISE(ABORT, 'Hisaab ledger rows cannot be changed'); END''';

  @override
  Future<List<Entry>> currentEntries() async {
    final rows = await _db.query('entries', where: 'current = 1', orderBy: 'at DESC, id DESC');
    return rows.map(Entry.fromRow).toList();
  }

  @override
  Future<List<Entry>> history(String gid) async {
    final rows = await _db.query('entries', where: 'gid = ?', whereArgs: [gid], orderBy: 'rev ASC');
    return rows.map(Entry.fromRow).toList();
  }

  @override
  Future<Entry> add(Entry e) async {
    final now = DateTime.now();
    final id = await _db.insert('entries', e.toRow(rev: 1, createdAt: now));
    return Entry.fromRow((await _db.query('entries', where: 'id = ?', whereArgs: [id])).single);
  }

  @override
  Future<Entry> revise(Entry e) async {
    return _db.transaction((tx) async {
      final latest = await tx.rawQuery('SELECT MAX(rev) AS r FROM entries WHERE gid = ?', [e.gid]);
      final rev = ((latest.first['r'] as int?) ?? 0) + 1;
      await tx.update('entries', {'current': 0}, where: 'gid = ? AND current = 1', whereArgs: [e.gid]);
      final id = await tx.insert('entries', e.toRow(rev: rev, createdAt: DateTime.now()));
      return Entry.fromRow((await tx.query('entries', where: 'id = ?', whereArgs: [id])).single);
    });
  }

  @override
  Future<Map<String, String>> readKv() async {
    final rows = await _db.query('kv');
    return {for (final r in rows) r['key'] as String: r['value'] as String};
  }

  @override
  Future<void> writeKv(Map<String, String> values) async {
    final b = _db.batch();
    values.forEach((k, v) => b.insert('kv', {'key': k, 'value': v}, conflictAlgorithm: ConflictAlgorithm.replace));
    await b.commit(noResult: true);
  }

  @override
  Future<List<PlanItem>> plans() async =>
      (await _db.query('plans', orderBy: 'next_due ASC')).map(PlanItem.fromRow).toList();

  @override
  Future<void> savePlan(PlanItem item) async {
    // Update in place; never REPLACE (that is a delete + insert under the hood).
    final n = await _db.update('plans', item.toRow(), where: 'id = ?', whereArgs: [item.id]);
    if (n == 0) await _db.insert('plans', item.toRow());
  }

  @override
  Future<List<PeriodClose>> closes() async =>
      (await _db.query('period_closes', orderBy: 'start_at DESC')).map(PeriodClose.fromRow).toList();

  @override
  Future<void> addClose(PeriodClose c) async => _db.insert('period_closes', c.toRow());

  Future<void> _upsert(String table, String id, Map<String, Object?> row) async {
    final n = await _db.update(table, row, where: 'id = ?', whereArgs: [id]);
    if (n == 0) await _db.insert(table, row);
  }

  @override
  Future<List<SmsRecord>> smsRecords({String? ref, String? key, SmsStatus? status}) async {
    final filters = <String, Object>{'ref': ?ref, 'key': ?key, 'status': ?status?.name};
    final where = filters.keys.map((c) => '$c = ?').toList();
    final args = filters.values.toList();
    final rows = await _db.query(
      'sms_seen',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'at DESC',
    );
    return rows.map(SmsRecord.fromRow).toList();
  }

  @override
  Future<void> saveSms(SmsRecord r) async {
    // Update in place; never REPLACE (that is a delete + insert under the hood).
    final n = await _db.update('sms_seen', r.toRow(), where: 'key = ?', whereArgs: [r.key]);
    if (n == 0) await _db.insert('sms_seen', r.toRow());
  }

  @override
  Future<bool> snapshotTo(String path) async {
    final f = File(path);
    if (await f.exists()) await f.delete();
    // VACUUM INTO makes a clean, consistent copy while the app keeps running.
    await _db.execute("VACUUM INTO '${path.replaceAll("'", "''")}'");
    return File(path).exists();
  }

  static Future<String> databaseFile() async => p.join(await getDatabasesPath(), fileName);

  /// Checks that [path] is a Hisaab database this app can open (used before restoring). Null = fine.
  static Future<String?> validate(String path) async {
    try {
      final db = await openReadOnlyDatabase(path);
      try {
        final v = await db.getVersion();
        if (v < 1) return 'This file is not a Hisaab backup.';
        if (v > schemaVersion) return 'This backup is from a newer Hisaab. Update the app first.';
        await db.rawQuery('SELECT COUNT(*) FROM entries');
        return null;
      } finally {
        await db.close();
      }
    } catch (_) {
      return 'This file is not a Hisaab backup.';
    }
  }

  /// Replaces the live database with a backup. The current one is copied to databases/safety first.
  /// The app must restart afterwards.
  Future<void> restoreFrom(String backupPath) async {
    final live = await databaseFile();
    final safety = Directory(p.join(p.dirname(live), 'safety'));
    await safety.create(recursive: true);
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
    await snapshotTo(p.join(safety.path, 'before-restore-$stamp.db'));
    await _db.close();
    for (final ext in ['-wal', '-shm', '-journal']) {
      final f = File('$live$ext');
      if (await f.exists()) await f.delete();
    }
    await File(backupPath).copy(live);
  }

  @override
  Future<List<Person>> people() async =>
      (await _db.query('people', orderBy: 'name COLLATE NOCASE')).map(Person.fromRow).toList();

  @override
  Future<void> savePerson(Person p) => _upsert('people', p.id, p.toRow());

  @override
  Future<List<Group>> groups() async =>
      (await _db.query('people_groups', orderBy: 'created_at DESC')).map(Group.fromRow).toList();

  @override
  Future<void> saveGroup(Group g) => _upsert('people_groups', g.id, g.toRow());

  @override
  Future<List<Deal>> currentDeals() async =>
      (await _db.query('deals', where: 'current = 1', orderBy: 'at DESC, id DESC')).map(Deal.fromRow).toList();

  @override
  Future<List<Deal>> dealHistory(String gid) async =>
      (await _db.query('deals', where: 'gid = ?', whereArgs: [gid], orderBy: 'rev ASC')).map(Deal.fromRow).toList();

  @override
  Future<Deal> addDeal(Deal d) async {
    final id = await _db.insert('deals', d.toRow(rev: 1, createdAt: DateTime.now()));
    return Deal.fromRow((await _db.query('deals', where: 'id = ?', whereArgs: [id])).single);
  }

  @override
  Future<Deal> reviseDeal(Deal d) => _db.transaction((tx) async {
    final latest = await tx.rawQuery('SELECT MAX(rev) AS r FROM deals WHERE gid = ?', [d.gid]);
    final rev = ((latest.first['r'] as int?) ?? 0) + 1;
    await tx.update('deals', {'current': 0}, where: 'gid = ? AND current = 1', whereArgs: [d.gid]);
    final id = await tx.insert('deals', d.toRow(rev: rev, createdAt: DateTime.now()));
    return Deal.fromRow((await tx.query('deals', where: 'id = ?', whereArgs: [id])).single);
  });
}

/// In-memory store with the same rules; used by tests and screenshot rendering.
class MemoryLedgerStore implements LedgerStore {
  /// [clock] stamps edit times; tests pass a fixed one so screens stay the same on every run.
  MemoryLedgerStore({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;
  final DateTime Function() _clock;
  final _rows = <Entry>[];
  final _current = <int, bool>{};
  final _kv = <String, String>{};
  int _id = 0;

  @override
  Future<List<Entry>> currentEntries() async {
    final list = _rows.where((e) => _current[e.rowId] == true).toList()
      ..sort((a, b) {
        final c = b.at.compareTo(a.at);
        return c != 0 ? c : b.rowId!.compareTo(a.rowId!);
      });
    return list;
  }

  @override
  Future<List<Entry>> history(String gid) async =>
      _rows.where((e) => e.gid == gid).toList()..sort((a, b) => a.rev.compareTo(b.rev));

  Entry _insert(Entry e, int rev) {
    final row = Entry.fromRow({...e.toRow(rev: rev, createdAt: _clock()), 'id': ++_id});
    _rows.add(row);
    _current[row.rowId!] = true;
    return row;
  }

  @override
  Future<Entry> add(Entry e) async => _insert(e, 1);

  @override
  Future<Entry> revise(Entry e) async {
    final hist = await history(e.gid);
    for (final h in hist) {
      _current[h.rowId!] = false;
    }
    return _insert(e, (hist.isEmpty ? 0 : hist.last.rev) + 1);
  }

  @override
  Future<Map<String, String>> readKv() async => Map.of(_kv);

  @override
  Future<void> writeKv(Map<String, String> values) async => _kv.addAll(values);

  final _plans = <String, PlanItem>{};
  final _closes = <PeriodClose>[];

  @override
  Future<List<PlanItem>> plans() async => _plans.values.toList()..sort((a, b) => a.nextDue.compareTo(b.nextDue));

  @override
  Future<void> savePlan(PlanItem item) async => _plans[item.id] = item;

  @override
  Future<List<PeriodClose>> closes() async => _closes.toList()..sort((a, b) => b.start.compareTo(a.start));

  @override
  Future<void> addClose(PeriodClose c) async => _closes.add(c);

  final _people = <String, Person>{};
  final _groups = <String, Group>{};
  final _deals = <Deal>[];
  final _dealCurrent = <int, bool>{};
  int _dealId = 0;

  @override
  Future<List<Person>> people() async =>
      _people.values.toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  @override
  Future<void> savePerson(Person p) async => _people[p.id] = p;

  @override
  Future<List<Group>> groups() async => _groups.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Future<void> saveGroup(Group g) async => _groups[g.id] = g;

  @override
  Future<List<Deal>> currentDeals() async => _deals.where((d) => _dealCurrent[d.rowId] == true).toList()
    ..sort((a, b) {
      final c = b.at.compareTo(a.at);
      return c != 0 ? c : b.rowId!.compareTo(a.rowId!);
    });

  @override
  Future<List<Deal>> dealHistory(String gid) async =>
      _deals.where((d) => d.gid == gid).toList()..sort((a, b) => a.rev.compareTo(b.rev));

  Deal _insertDeal(Deal d, int rev) {
    final row = Deal.fromRow({...d.toRow(rev: rev, createdAt: _clock()), 'id': ++_dealId});
    _deals.add(row);
    _dealCurrent[row.rowId!] = true;
    return row;
  }

  @override
  Future<Deal> addDeal(Deal d) async => _insertDeal(d, 1);

  @override
  Future<bool> snapshotTo(String path) async => false;

  final _sms = <String, SmsRecord>{};

  @override
  Future<List<SmsRecord>> smsRecords({String? ref, String? key, SmsStatus? status}) async =>
      _sms.values
          .where((r) => (ref == null || r.ref == ref) && (key == null || r.key == key) && (status == null || r.status == status))
          .toList()
        ..sort((a, b) => b.at.compareTo(a.at));

  @override
  Future<void> saveSms(SmsRecord r) async => _sms[r.key] = r;

  @override
  Future<Deal> reviseDeal(Deal d) async {
    final h = await dealHistory(d.gid);
    for (final x in h) {
      _dealCurrent[x.rowId!] = false;
    }
    return _insertDeal(d, (h.isEmpty ? 0 : h.last.rev) + 1);
  }
}
