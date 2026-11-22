// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../data/models.dart';
import '../data/people_models.dart';
import '../data/plan_models.dart';
import '../data/store.dart';
import '../state/app_state.dart';

/// Hisaab import files (JSON). Only ever ADDS: people, groups, deals and entries that already exist
/// (same id) are skipped, nothing is overwritten or deleted. Settings in the file (salary day,
/// salary breakdown, starting money) replace the current ones.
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
  List<Map<String, dynamic>> get people => _list('people');
  List<Map<String, dynamic>> get groups => _list('groups');
  List<Map<String, dynamic>> get deals => _list('deals');
  List<Map<String, dynamic>> get entries => _list('entries');
  List<Map<String, dynamic>> get plans => _list('plans');
  Map<String, dynamic>? get profile => data['profile'] as Map<String, dynamic>?;
  Map<String, dynamic>? get plan => data['plan'] as Map<String, dynamic>?;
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
  static Future<String> apply(AppState s, ImportFile f) async {
    final now = s.now();
    var people = 0, groups = 0, deals = 0, entries = 0;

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
    for (final x in f.people) {
      if (s.personById(x['id'] as String) != null) continue;
      await s.savePerson(
        Person(
          id: x['id'] as String,
          name: x['name'] as String,
          phone: (x['phone'] as String?) ?? '',
          upi: (x['upi'] as String?) ?? '',
          color: (x['color'] as int?) ?? 0xFF5AB4FF,
          createdAt: now,
          kind: (x['kind'] as String?) ?? 'person',
        ),
      );
      people++;
    }
    for (final g in f.groups) {
      if (s.groupById(g['id'] as String) != null) continue;
      await s.saveGroup(
        Group(
          id: g['id'] as String,
          name: g['name'] as String,
          icon: (g['icon'] as String?) ?? 'home',
          color: (g['color'] as int?) ?? 0xFFA594FF,
          members: (g['members'] as List<dynamic>).cast<String>(),
          createdAt: now,
        ),
      );
      groups++;
    }
    // Replace older lines (e.g. opening balances now covered by full history). Voided, never deleted.
    for (final gid in ((f.data['void_deals'] as List<dynamic>?) ?? const []).cast<String>()) {
      final d = s.dealByGid(gid);
      if (d != null && !d.voided) await s.setDealVoid(d, true);
    }
    for (final d in f.deals) {
      final gid = d['gid'] as String;
      if ((await s.dealHistory(gid)).isNotEmpty) continue;
      final added = await s.addDeal(
        Deal(
          gid: gid,
          kind: d['kind'] == 'settle' ? DealKind.settle : DealKind.split,
          title: d['title'] as String,
          total: d['total'] as int,
          payer: d['payer'] as String,
          shares: (d['shares'] as Map<String, dynamic>).map((k, v) => MapEntry(k, v as int)),
          mode: SplitMode.exact,
          groupId: d['group'] as String?,
          at: _at(d['at'], now),
          note: (d['note'] as String?) ?? '',
          category: (d['category'] as String?) ?? 'Other',
          createdAt: now,
        ),
      );
      if (d['voided'] == true) await s.setDealVoid(added, true);
      deals++;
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
          splitWith: ((x['splitWith'] as List<dynamic>?) ?? const []).cast<String>(),
          splitGroup: x['splitGroup'] as String?,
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
    try {
      await f.file.rename('${f.file.path}.imported');
    } catch (_) {}
    final parts = [
      if (people > 0) '$people people',
      if (groups > 0) '$groups ${groups == 1 ? 'group' : 'groups'}',
      if (deals > 0) '$deals balances',
      if (entries > 0) '$entries entries',
      if (plans > 0) '$plans bills & deposits',
    ];
    return parts.isEmpty ? 'Settings updated' : 'Added ${parts.join(', ')}';
  }
}
