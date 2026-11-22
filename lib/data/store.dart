// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'models.dart';

/// Storage behind the app. The ledger is append-only: see [Entry].
abstract class LedgerStore {
  Future<List<Entry>> currentEntries();
  Future<List<Entry>> history(String gid);
  Future<Entry> add(Entry e);
  Future<Entry> revise(Entry e);
  Future<Map<String, String>> readKv();
  Future<void> writeKv(Map<String, String> values);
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

  static const schemaVersion = 1;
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
    // Future versions: `if (from < 2) { ALTER TABLE ... ADD COLUMN ... }` - additive only.
  }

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
}

/// In-memory store with the same rules; used by tests and screenshot rendering.
class MemoryLedgerStore implements LedgerStore {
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
    final row = Entry.fromRow({...e.toRow(rev: rev, createdAt: DateTime.now()), 'id': ++_id});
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
}
