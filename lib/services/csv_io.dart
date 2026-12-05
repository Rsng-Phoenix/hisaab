// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:convert';
import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/categories.dart';
import '../data/models.dart';
import '../data/money.dart';
import '../state/app_state.dart';

/// One CSV layout for export AND import, so an exported file can be edited in Excel / Sheets and imported back.
///
/// Columns: Date, Time, Type, Name, Amount, Category, Paid via, Note, Starred, Status
/// Types:   Spent, Received, Saved (moved to your savings)
/// Files exported before v1.15.0 may also have split / loan rows (Lent, Borrowed, Got back, Paid back, or a
/// Spent row with "Split with"): splitting was removed, so those rows are skipped and counted.
class CsvIo {
  static const headers = [
    'Date',
    'Time',
    'Type',
    'Name',
    'Amount',
    'Category',
    'Paid via',
    'Note',
    'Starred',
    'Status',
  ];

  // ---------------------------------------------------------------- writing

  static String _cell(Object? c) {
    final v = '${c ?? ''}';
    return v.contains(RegExp(r'[",\n\r]')) ? '"${v.replaceAll('"', '""')}"' : v;
  }

  static String encode(List<List<Object?>> rows) => rows.map((r) => r.map(_cell).join(',')).join('\r\n');

  static String _amt(int paise) => paise % 100 == 0 ? '${paise ~/ 100}' : (paise / 100).toStringAsFixed(2);

  /// Everything in the ledger as rows (current versions; voided ones marked).
  static List<List<Object?>> exportRows(AppState s) {
    final d = DateFormat('yyyy-MM-dd'), t = DateFormat('HH:mm');
    final rows = <(DateTime, List<Object?>)>[];
    for (final e in s.entries) {
      rows.add((
        e.at,
        [
          d.format(e.at),
          t.format(e.at),
          e.kind.label,
          e.title,
          _amt(e.paise),
          e.category,
          e.method,
          e.note,
          e.important ? 'yes' : '',
          e.voided ? 'void' : '',
        ],
      ));
    }
    rows.sort((a, b) => a.$1.compareTo(b.$1));
    return [headers, ...rows.map((r) => r.$2)];
  }

  static Future<void> export(AppState s) async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/Hisaab-${DateFormat('yyyy-MM-dd').format(s.now())}.csv');
    // BOM so Excel opens the rupee sign and names correctly.
    await f.writeAsString('﻿${encode(exportRows(s))}', encoding: utf8);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(f.path, mimeType: 'text/csv')],
        subject: 'Hisaab export',
      ),
    );
  }

  /// Sample to fill in: headers, one example of every kind of row, and how-to notes.
  static String sample() => encode([
    headers,
    ['2026-11-20', '09:15', 'Spent', 'Chai and samosa', '45', 'Food', 'GPay', '', '', ''],
    ['2026-11-20', '13:30', 'Spent', 'Blinkit order', '640', 'Quick commerce', 'PhonePe', 'Groceries', 'yes', ''],
    ['2026-11-01', '10:00', 'Received', 'Salary', '25000', 'Salary', 'Bank', '', '', ''],
    ['2026-11-02', '18:00', 'Saved', 'Monthly SIP', '3000', 'Investment', 'Bank', '', '', ''],
    [],
    ['# How to fill: one row per payment. Date as YYYY-MM-DD (or DD/MM/YYYY), Time as HH:MM (optional).'],
    ['# Type: Spent, Received, Saved. Amount in rupees (1200 or 1,200.50). Starred: yes or empty.'],
    ['# Delete these example rows and the # lines before importing. Importing the same row twice is skipped.'],
  ]);

  static Future<void> shareSample() async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/Hisaab-import-sample.csv');
    await f.writeAsString('﻿${sample()}', encoding: utf8);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(f.path, mimeType: 'text/csv')],
        subject: 'Hisaab import sample',
      ),
    );
  }

  // ---------------------------------------------------------------- reading

  /// RFC 4180-ish parser (quotes, doubled quotes, commas and newlines inside quotes).
  static List<List<String>> decode(String text) {
    if (text.startsWith('﻿')) text = text.substring(1);
    final rows = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var quoted = false;
    for (var i = 0; i < text.length; i++) {
      final c = text[i];
      if (quoted) {
        if (c == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            quoted = false;
          }
        } else {
          cell.write(c);
        }
      } else if (c == '"') {
        quoted = true;
      } else if (c == ',') {
        row.add(cell.toString());
        cell.clear();
      } else if (c == '\n' || c == '\r') {
        if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
        row.add(cell.toString());
        cell.clear();
        rows.add(row);
        row = <String>[];
      } else {
        cell.write(c);
      }
    }
    if (cell.isNotEmpty || row.isNotEmpty) {
      row.add(cell.toString());
      rows.add(row);
    }
    return rows;
  }

  static DateTime? _date(String d, String t) {
    d = d.trim();
    DateTime? day;
    final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(d);
    final dmy = RegExp(r'^(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{2,4})').firstMatch(d);
    if (iso != null) {
      day = DateTime(int.parse(iso[1]!), int.parse(iso[2]!), int.parse(iso[3]!));
    } else if (dmy != null) {
      var y = int.parse(dmy[3]!);
      if (y < 100) y += 2000;
      day = DateTime(y, int.parse(dmy[2]!), int.parse(dmy[1]!));
    }
    if (day == null) return null;
    final tm = RegExp(r'^(\d{1,2}):(\d{2})\s*([aApP][mM])?').firstMatch(t.trim());
    if (tm == null) return DateTime(day.year, day.month, day.day, 12);
    var h = int.parse(tm[1]!);
    final ap = tm[3]?.toLowerCase();
    if (ap == 'pm' && h < 12) h += 12;
    if (ap == 'am' && h == 12) h = 0;
    return DateTime(day.year, day.month, day.day, h, int.parse(tm[2]!));
  }

  static int _paise(String v) => parsePaise(v.replaceAll(RegExp(r'[₹,\s]|Rs\.?', caseSensitive: false), ''));

  /// Reads a CSV into a plan of what would be imported (nothing is written yet).
  static CsvImport parse(String text) {
    final rows = decode(text);
    final out = CsvImport();
    if (rows.isEmpty) {
      out.errors.add('The file is empty.');
      return out;
    }
    final head = rows.first.map((h) => h.trim().toLowerCase()).toList();
    int col(String name) => head.indexOf(name.toLowerCase());
    if (col('date') < 0 || col('type') < 0 || col('amount') < 0) {
      out.errors.add('Missing columns. Use the sample file: Date, Type and Amount are needed.');
      return out;
    }
    String get(List<String> r, String name) {
      final i = col(name);
      return i < 0 || i >= r.length ? '' : r[i].trim();
    }

    for (var n = 1; n < rows.length; n++) {
      final r = rows[n];
      if (r.every((c) => c.trim().isEmpty) || r.first.trim().startsWith('#')) continue;
      final line = n + 1;
      final at = _date(get(r, 'date'), get(r, 'time'));
      // "Saved" is what the app shows; older files say "Moved". Both mean the same.
      final raw = get(r, 'type').toLowerCase();
      final type = raw == 'saved' ? 'moved' : raw;
      final amount = _paise(get(r, 'amount'));
      if (at == null) {
        out.errors.add('Line $line: date not understood ("${get(r, 'date')}")');
        continue;
      }
      if (amount <= 0) {
        out.errors.add('Line $line: amount missing');
        continue;
      }
      // Old exports: loans, settle-ups and shared bills are money with people, which Hisaab no longer tracks.
      const peopleTypes = ['lent', 'borrowed', 'got back', 'paid back'];
      if (peopleTypes.contains(type) || (type == 'spent' && get(r, 'split with').isNotEmpty)) {
        out.splitSkipped++;
        continue;
      }
      if (!['spent', 'received', 'moved'].contains(type)) {
        out.errors.add('Line $line: type "${get(r, 'type')}" not known');
        continue;
      }
      out.rows.add(
        CsvRow(
          line: line,
          at: at,
          type: type,
          name: get(r, 'name'),
          paise: amount,
          category: get(r, 'category'),
          method: get(r, 'paid via'),
          note: get(r, 'note'),
          starred: ['yes', 'y', 'true', '1', '★'].contains(get(r, 'starred').toLowerCase()),
          voided: get(r, 'status').toLowerCase() == 'void',
        ),
      );
    }
    return out;
  }

  /// Writes the rows into Hisaab. Rows already imported before (same fingerprint) are skipped.
  static Future<String> apply(AppState s, CsvImport plan) async {
    var added = 0, skipped = 0;
    for (final r in plan.rows) {
      final gid = 'csv-${r.fingerprint}';
      if ((await s.history(gid)).isNotEmpty) {
        skipped++;
        continue;
      }
      final cat = r.category.isEmpty ? (knownCategory(r.name) ?? 'Other') : r.category;
      final title = r.name.isEmpty ? cat : r.name;
      final e = await s.add(
        Entry(
          gid: gid,
          kind: EntryKind.parse(r.type),
          paise: r.paise,
          title: title,
          category: cat,
          method: r.method.isEmpty ? 'UPI' : r.method,
          at: r.at,
          note: r.note,
          important: r.starred,
          createdAt: s.now(),
        ),
      );
      if (r.voided) await s.setVoid(e, true);
      added++;
    }
    final parts = [
      'Added $added',
      if (skipped > 0) 'skipped $skipped already there',
      if (plan.splitSkipped > 0) '${plan.splitSkipped} split / loan rows left out',
    ];
    return parts.join(' · ');
  }
}

class CsvRow {
  CsvRow({
    required this.line,
    required this.at,
    required this.type,
    required this.name,
    required this.paise,
    required this.category,
    required this.method,
    required this.note,
    required this.starred,
    required this.voided,
  });
  final int line;
  final DateTime at;
  final String type, name, category, method, note;
  final int paise;
  final bool starred, voided;

  /// Same row in the same or a re-exported file -> same id -> imported only once.
  String get fingerprint {
    final key = [
      at.millisecondsSinceEpoch,
      type,
      name.toLowerCase(),
      paise,
      // Person and split columns were part of the key; kept empty so older imports still match.
      '',
      '',
    ].join('|');
    var h = 0xcbf29ce484222325;
    for (final b in utf8.encode(key)) {
      h ^= b;
      h = (h * 0x100000001b3) & 0x7fffffffffffffff;
    }
    return h.toRadixString(36);
  }
}

class CsvImport {
  final rows = <CsvRow>[];
  final errors = <String>[];

  /// Split / loan rows from files exported before splitting was removed (left out, not errors).
  int splitSkipped = 0;
  int get spent => rows.where((r) => r.type == 'spent').fold(0, (a, r) => a + r.paise);
  int get received => rows.where((r) => r.type == 'received').fold(0, (a, r) => a + r.paise);
}
