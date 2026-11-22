// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:convert';
import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/categories.dart';
import '../data/models.dart';
import '../data/money.dart';
import '../data/people_models.dart';
import '../data/store.dart';
import '../state/app_state.dart';

/// One CSV layout for export AND import, so an exported file can be edited in Excel / Sheets and imported back.
///
/// Columns: Date, Time, Type, Name, Amount, Category, Paid via, Note, Starred, Person, Split with, Paid by,
///          Your share, Group, Status
/// Types:   Spent, Received, Saved (moved to your savings)
///          Lent, Borrowed, Got back, Paid back (money with one Person)
///          A Spent row with "Split with" (names separated by ;) is a shared bill: Amount = whole bill,
///          Paid by = You or a name, Your share = optional (else split equally).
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
    'Person',
    'Split with',
    'Paid by',
    'Your share',
    'Group',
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
    // Own entries that are not "your share" of a split (those are written as the split itself).
    for (final e in s.entries) {
      if (e.dealId != null || (e.link?.startsWith('d:') ?? false)) continue;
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
          '',
          '',
          '',
          '',
          '',
          e.voided ? 'void' : '',
        ],
      ));
    }
    for (final x in s.deals) {
      if (!x.involvesMe) continue;
      final g = x.groupId == null ? '' : (s.groupById(x.groupId!)?.name ?? '');
      final status = x.voided ? 'void' : '';
      final mine = s.entryForDeal(x.gid);
      if (x.kind == DealKind.settle) {
        final to = x.shares.keys.first;
        final iPaid = x.payer == me;
        rows.add((
          x.at,
          [
            d.format(x.at),
            t.format(x.at),
            iPaid ? 'Paid back' : 'Got back',
            x.title,
            _amt(x.total),
            x.category,
            '',
            x.note,
            '',
            s.nameOf(iPaid ? to : x.payer),
            '',
            '',
            '',
            g,
            status,
          ],
        ));
        continue;
      }
      final loan = x.shares.length == 1 && !x.shares.containsKey(x.payer);
      if (loan) {
        final lent = x.payer == me;
        rows.add((
          x.at,
          [
            d.format(x.at),
            t.format(x.at),
            lent ? 'Lent' : 'Borrowed',
            x.title,
            _amt(x.total),
            x.category,
            '',
            x.note,
            '',
            s.nameOf(lent ? x.shares.keys.first : x.payer),
            '',
            '',
            '',
            g,
            status,
          ],
        ));
        continue;
      }
      rows.add((
        x.at,
        [
          d.format(x.at),
          t.format(x.at),
          'Spent',
          x.title,
          _amt(x.total),
          x.category,
          mine?.method ?? '',
          x.note,
          (mine?.important ?? false) ? 'yes' : '',
          '',
          x.shares.keys.where((k) => k != me).map(s.nameOf).join('; '),
          x.payer == me ? 'You' : s.nameOf(x.payer),
          _amt(x.shareOf(me)),
          g,
          status,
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
    ['2026-11-20', '09:15', 'Spent', 'Chai and samosa', '45', 'Food', 'GPay', '', '', '', '', '', '', '', ''],
    [
      '2026-11-20',
      '13:30',
      'Spent',
      'Blinkit order',
      '640',
      'Quick commerce',
      'PhonePe',
      'Groceries',
      'yes',
      '',
      '',
      '',
      '',
      '',
      '',
    ],
    [
      '2026-11-21',
      '21:00',
      'Spent',
      'Dinner',
      '1200',
      'Food',
      'POP',
      'Split 3 ways',
      '',
      '',
      'Asha; Ravi',
      'You',
      '',
      '',
      '',
    ],
    ['2026-11-21', '22:00', 'Spent', 'Movie', '900', 'Fun', '', 'Ravi paid', '', '', 'Ravi', 'Ravi', '450', '', ''],
    ['2026-11-01', '10:00', 'Received', 'Salary', '25000', 'Salary', 'Bank', '', '', '', '', '', '', '', ''],
    ['2026-11-02', '18:00', 'Saved', 'Monthly SIP', '3000', 'Investment', 'Bank', '', '', '', '', '', '', '', ''],
    ['2026-11-05', '12:00', 'Lent', 'Cab fare', '500', 'Other', '', '', '', 'Ravi', '', '', '', '', ''],
    ['2026-11-06', '12:00', 'Borrowed', 'Lunch money', '200', 'Other', '', '', '', 'Asha', '', '', '', '', ''],
    ['2026-11-09', '19:00', 'Got back', 'Ravi paid me', '500', 'Other', '', '', '', 'Ravi', '', '', '', '', ''],
    ['2026-11-10', '19:00', 'Paid back', 'Paid Asha', '200', 'Other', '', '', '', 'Asha', '', '', '', '', ''],
    [],
    ['# How to fill: one row per payment. Date as YYYY-MM-DD (or DD/MM/YYYY), Time as HH:MM (optional).'],
    ['# Type: Spent, Received, Saved, Lent, Borrowed, Got back, Paid back. Amount in rupees (1200 or 1,200.50).'],
    [
      '# Shared bill: Type Spent + Split with (names separated by ;) + Paid by (You or a name). Your share is optional; empty = split equally.',
    ],
    ['# Lent / Borrowed / Got back / Paid back need a Person. New names are added to People automatically.'],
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
      const types = ['spent', 'received', 'moved', 'lent', 'borrowed', 'got back', 'paid back'];
      if (!types.contains(type)) {
        out.errors.add('Line $line: type "${get(r, 'type')}" not known');
        continue;
      }
      final person = get(r, 'person');
      if (['lent', 'borrowed', 'got back', 'paid back'].contains(type) && person.isEmpty) {
        out.errors.add('Line $line: ${get(r, 'type')} needs a Person');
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
          person: person,
          splitWith: get(
            r,
            'split with',
          ).split(RegExp(r'[;|]')).map((x) => x.trim()).where((x) => x.isNotEmpty).toList(),
          paidBy: get(r, 'paid by'),
          yourShare: _paise(get(r, 'your share')),
          group: get(r, 'group'),
          voided: get(r, 'status').toLowerCase() == 'void',
        ),
      );
    }
    return out;
  }

  /// Writes the rows into Hisaab. Rows already imported before (same fingerprint) are skipped.
  static Future<String> apply(AppState s, CsvImport plan) async {
    var added = 0, skipped = 0, people = 0;
    Future<String> personId(String name) async {
      if (name.toLowerCase() == 'you' || name.toLowerCase() == 'me') return me;
      for (final p in s.people) {
        if (p.name.toLowerCase() == name.toLowerCase()) return p.id;
      }
      const colors = [0xFF5AB4FF, 0xFFA594FF, 0xFFFF6FB5, 0xFFFF9F43, 0xFF7BD389, 0xFF4DD4E8];
      final p = Person(id: newGid(), name: name, color: colors[s.people.length % colors.length], createdAt: s.now());
      await s.savePerson(p);
      people++;
      return p.id;
    }

    for (final r in plan.rows) {
      final gid = 'csv-${r.fingerprint}';
      if ((await s.history(gid)).isNotEmpty || (await s.dealHistory(gid)).isNotEmpty) {
        skipped++;
        continue;
      }
      final cat = r.category.isEmpty ? (knownCategory(r.name) ?? 'Other') : r.category;
      final title = r.name.isEmpty ? cat : r.name;
      final method = r.method.isEmpty ? 'UPI' : r.method;
      String? groupId;
      if (r.group.isNotEmpty) {
        for (final g in s.groups) {
          if (g.name.toLowerCase() == r.group.toLowerCase()) groupId = g.id;
        }
      }
      if (['spent', 'received', 'moved'].contains(r.type) && r.splitWith.isEmpty) {
        final e = await s.add(
          Entry(
            gid: gid,
            kind: EntryKind.parse(r.type),
            paise: r.paise,
            title: title,
            category: cat,
            method: method,
            at: r.at,
            note: r.note,
            important: r.starred,
            createdAt: s.now(),
          ),
        );
        if (r.voided) await s.setVoid(e, true);
        added++;
        continue;
      }
      Deal deal;
      if (r.type == 'spent') {
        final others = [for (final n in r.splitWith) await personId(n)];
        final payer = r.paidBy.isEmpty ? me : await personId(r.paidBy);
        final everyone = {me, ...others, if (payer != me) payer}.toList();
        Map<String, int> shares;
        if (r.yourShare > 0 && r.yourShare <= r.paise) {
          final rest = everyone.where((x) => x != me).toList();
          shares = {me: r.yourShare};
          final left = r.paise - r.yourShare;
          for (var i = 0; i < rest.length; i++) {
            shares[rest[i]] = left ~/ rest.length + (i < left % rest.length ? 1 : 0);
          }
        } else {
          final base = r.paise ~/ everyone.length;
          shares = {
            for (var i = 0; i < everyone.length; i++) everyone[i]: base + (i < r.paise % everyone.length ? 1 : 0),
          };
        }
        deal = Deal(
          gid: gid,
          title: title,
          total: r.paise,
          payer: payer,
          shares: shares,
          mode: SplitMode.exact,
          groupId: groupId,
          at: r.at,
          note: r.note,
          category: cat,
          createdAt: s.now(),
        );
      } else {
        final pid = await personId(r.person);
        final (payer, to, settle) = switch (r.type) {
          'lent' => (me, pid, false),
          'borrowed' => (pid, me, false),
          'got back' => (pid, me, true),
          _ => (me, pid, true), // paid back
        };
        deal = Deal(
          gid: gid,
          kind: settle ? DealKind.settle : DealKind.split,
          title: r.name.isEmpty ? '${r.type[0].toUpperCase()}${r.type.substring(1)}' : r.name,
          total: r.paise,
          payer: payer,
          shares: {to: r.paise},
          mode: SplitMode.exact,
          groupId: groupId,
          at: r.at,
          note: r.note,
          category: r.category.isEmpty ? 'Other' : r.category,
          createdAt: s.now(),
        );
      }
      final saved = await s.addDeal(deal, method: method);
      if (r.voided) await s.setDealVoid(saved, true);
      added++;
    }
    final parts = [
      'Added $added',
      if (skipped > 0) 'skipped $skipped already there',
      if (people > 0) '$people new people',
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
    required this.person,
    required this.splitWith,
    required this.paidBy,
    required this.yourShare,
    required this.group,
    required this.voided,
  });
  final int line;
  final DateTime at;
  final String type, name, category, method, note, person, paidBy, group;
  final int paise, yourShare;
  final bool starred, voided;
  final List<String> splitWith;

  /// Same row in the same or a re-exported file -> same id -> imported only once.
  String get fingerprint {
    final key = [
      at.millisecondsSinceEpoch,
      type,
      name.toLowerCase(),
      paise,
      person.toLowerCase(),
      splitWith.join(';'),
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
  int get spent => rows.where((r) => r.type == 'spent').fold(0, (a, r) => a + r.paise);
  int get received => rows.where((r) => r.type == 'received').fold(0, (a, r) => a + r.paise);
}
