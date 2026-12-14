// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../data/models.dart';
import '../data/plan_models.dart';
import '../data/store.dart';
import '../state/app_state.dart';
import '../state/splits.dart';

/// Hisaab import files (JSON). Only ever ADDS: bills and entries that already exist (same id) are
/// skipped, nothing is overwritten or deleted. Settings in the file (salary day, salary breakdown,
/// starting money) replace the current ones. Files made before v1.15.0 may still carry people,
/// groups and deals in the old format; those are ignored. A "split" section (one group's bills and
/// payments, from 14 Dec 2026) goes to the Split tab.
///
/// Files are picked up from the app's own folder on the phone:
///   /sdcard/Android/data/com.blackwolf.hisaab/files/import/*.json
/// After a successful import the file is renamed to *.imported.
class ImportFile {
  ImportFile(this.file, this.data);
  final File file;
  final Map<String, dynamic> data;

  String get label => (data['label'] as String?) ?? file.uri.pathSegments.last;
  List<Map<String, dynamic>> _list(String k) => ((data[k] as List<dynamic>?) ?? const []).cast<Map<String, dynamic>>();
  List<Map<String, dynamic>> get entries => _list('entries');
  List<Map<String, dynamic>> get plans => _list('plans');
  Map<String, dynamic>? get profile => data['profile'] as Map<String, dynamic>?;
  Map<String, dynamic>? get plan => data['plan'] as Map<String, dynamic>?;

  /// A split group's history (bills and payments), if the file has one.
  SplitImport? get split => data['split'] is Map ? SplitImport(Map<String, dynamic>.from(data['split'] as Map)) : null;
}

class Importer {
  static Future<Directory?> folder() async {
    try {
      final base = await getExternalStorageDirectory();
      if (base == null) return null;
      final d = Directory('${base.path}/import');
      await d.create(recursive: true);
      return d;
    } catch (_) {
      return null;
    }
  }

  /// Import files waiting on the phone (bad files are ignored).
  static Future<List<ImportFile>> pending() async {
    final d = await folder();
    if (d == null) return const [];
    final out = <ImportFile>[];
    for (final f in d.listSync().whereType<File>().where((f) => f.path.toLowerCase().endsWith('.json'))) {
      try {
        final data = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        if (data['hisaab_import'] == 1) out.add(ImportFile(f, data));
      } catch (_) {}
    }
    return out;
  }

  static DateTime _at(Object? v, DateTime fallback) => v is String ? (DateTime.tryParse(v) ?? fallback) : fallback;

  /// Applies the file and returns a short summary. Safe to run twice (duplicates are skipped).
  /// [names]: for a split section, each name in the file -> one of your people's ids (null = new).
  static Future<String> apply(AppState s, ImportFile f, {Map<String, String?> names = const {}}) async {
    final now = s.now();
    var entries = 0;

    final pr = f.profile;
    if (pr != null) {
      await s.saveProfile(
        s.profile.copyWith(
          salaryDay: pr['salaryDay'] as int?,
          monthlyPaise: pr['monthlyPaise'] as int?,
          name: pr['name'] as String?,
          since: pr['since'] is String ? DateTime.tryParse(pr['since'] as String) : null,
        ),
      );
    }
    final pl = f.plan;
    if (pl != null) {
      await s.saveMoneyPlan(
        s.plan.copyWith(
          startBalance: pl['startBalance'] as int?,
          salary: pl['salary'] == null
              ? null
              : (pl['salary'] as List<dynamic>).map((e) => SalaryLine.fromJson(e as Map<String, dynamic>)).toList(),
        ),
      );
    }
    var plans = 0;
    for (final x in f.plans) {
      if (s.planById(x['id'] as String) != null) continue;
      await s.savePlanItem(
        PlanItem(
          id: x['id'] as String,
          type: PlanType.values.firstWhere((t) => t.name == x['type'], orElse: () => PlanType.payment),
          name: x['name'] as String,
          icon: (x['icon'] as String?) ?? 'other',
          color: (x['color'] as int?) ?? 0xFF5AB4FF,
          paise: x['paise'] as int,
          cycleMonths: (x['cycle'] as int?) ?? 1,
          nextDue: _at(x['nextDue'], now),
          spread: (x['spread'] as bool?) ?? true,
          category: (x['category'] as String?) ?? 'Bills',
          createdAt: _at(x['createdAt'], now),
          note: (x['note'] as String?) ?? '',
          renews: (x['renews'] as bool?) ?? true,
          keep: (x['keep'] as int?) ?? 0,
        ),
      );
      plans++;
    }
    for (final e in f.entries) {
      final gid = (e['gid'] as String?) ?? newGid();
      if ((await s.history(gid)).isNotEmpty) continue;
      await s.add(
        Entry(
          gid: gid,
          kind: EntryKind.parse(e['kind'] as String),
          paise: e['paise'] as int,
          title: e['title'] as String,
          category: (e['category'] as String?) ?? 'Other',
          method: (e['method'] as String?) ?? 'UPI',
          at: _at(e['at'], now),
          note: (e['note'] as String?) ?? '',
          createdAt: now,
        ),
      );
      entries++;
    }
    final sp = f.split;
    final splitMsg = sp == null ? null : await s.importSplit(sp, names);
    try {
      await f.file.rename('${f.file.path}.imported');
    } catch (_) {}
    final parts = [if (entries > 0) '$entries entries', if (plans > 0) '$plans bills & deposits'];
    if (splitMsg != null) return parts.isEmpty ? splitMsg : 'Added ${parts.join(', ')}. $splitMsg';
    return parts.isEmpty ? 'Settings updated' : 'Added ${parts.join(', ')}';
  }
}
