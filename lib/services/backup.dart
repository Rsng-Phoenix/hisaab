// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/store.dart';
import '../state/app_state.dart';

/// Backups are complete copies of the Hisaab database (every entry and every past version).
/// * Automatic: once a day, kept in the app's own folder on the phone (last 14). Survives app updates.
/// * Saved: "Save backup" sends a copy to Google Drive / Files / anywhere via the share menu - this one
///   survives losing the phone.
class Backup {
  static const keep = 14;

  static Future<Directory?> folder() async {
    try {
      final base = await getExternalStorageDirectory();
      if (base == null) return null;
      final d = Directory('${base.path}/backups');
      await d.create(recursive: true);
      return d;
    } catch (_) {
      return null;
    }
  }

  static String _name(DateTime t) => 'Hisaab-backup-${DateFormat('yyyy-MM-dd_HHmm').format(t)}.hisaab';

  /// Daily automatic copy (cheap: runs at most once a day, at app start).
  static Future<void> autoDaily(AppState s) async {
    try {
      final last = int.tryParse(s.setting('backup.auto') ?? '');
      final now = DateTime.now();
      if (last != null && now.difference(DateTime.fromMillisecondsSinceEpoch(last)).inHours < 20) return;
      final d = await folder();
      if (d == null) return;
      if (!await s.store.snapshotTo('${d.path}/${_name(now)}')) return;
      await s.setSetting('backup.auto', '${now.millisecondsSinceEpoch}');
      final files = d.listSync().whereType<File>().where((f) => f.path.endsWith('.hisaab')).toList()
        ..sort((a, b) => b.path.compareTo(a.path));
      for (final f in files.skip(keep)) {
        await f.delete();
      }
    } catch (_) {}
  }

  /// Automatic copies on the phone, newest first.
  static Future<List<File>> list() async {
    final d = await folder();
    if (d == null) return const [];
    return d.listSync().whereType<File>().where((f) => f.path.endsWith('.hisaab')).toList()
      ..sort((a, b) => b.path.compareTo(a.path));
  }

  /// Makes a fresh copy and opens the share menu (Save to Drive, Files, mail...).
  static Future<bool> saveOffPhone(AppState s) async {
    final dir = await getTemporaryDirectory();
    final now = DateTime.now();
    final path = '${dir.path}/${_name(now)}';
    if (!await s.store.snapshotTo(path)) return false;
    final r = await SharePlus.instance.share(
      ShareParams(
        files: [XFile(path, mimeType: 'application/octet-stream')],
        subject: 'Hisaab backup',
      ),
    );
    if (r.status == ShareResultStatus.success || r.status == ShareResultStatus.unavailable) {
      await s.setSetting('backup.saved', '${now.millisecondsSinceEpoch}');
    }
    return true;
  }

  /// Checks a picked file. Null when it is a good Hisaab backup, otherwise the reason.
  static Future<String?> check(String path) => SqlLedgerStore.validate(path);

  /// Replaces everything with the backup (current data is kept in a safety copy first).
  static Future<void> restore(AppState s, String path) async {
    final store = s.store;
    if (store is! SqlLedgerStore) return;
    await store.restoreFrom(path);
  }
}
