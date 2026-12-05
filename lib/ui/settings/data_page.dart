// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../services/backup.dart';
import '../../data/money.dart';
import '../../services/csv_io.dart';
import '../../services/exporter.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../home/close_period_sheet.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

String _ago(DateTime? t, DateTime now) {
  if (t == null) return 'never';
  final d = now.difference(t);
  if (d.inMinutes < 2) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  if (d.inDays == 1) return 'yesterday';
  return '${d.inDays} days ago';
}

/// Restore flow (also used from first-run setup): pick a file, check it, confirm, replace, restart.
Future<void> restoreFromFile(BuildContext context, {String? path}) async {
  final s = AppScope.read(context);
  var file = path;
  if (file == null) {
    final picked = await FilePicker.pickFiles(dialogTitle: 'Pick a Hisaab backup');
    if (picked.isEmpty || picked.first.path == null) return;
    file = picked.first.path!;
  }
  final problem = await Backup.check(file);
  if (!context.mounted) return;
  if (problem != null) {
    toast(context, problem);
    return;
  }
  final ok = await confirm(
    context,
    'Restore this backup?',
    'Everything in Hisaab is replaced by the backup. Your current data is saved in a safety copy first. Hisaab will close; open it again.',
    yes: 'Restore',
    danger: true,
  );
  if (!ok) return;
  await Backup.restore(s, file);
  await SystemNavigator.pop();
}

Future<void> _importCsv(BuildContext context) async {
  final picked = await FilePicker.pickFiles(dialogTitle: 'Pick a CSV file');
  if (picked.isEmpty || picked.first.path == null || !context.mounted) return;
  final text = await File(picked.first.path!).readAsString();
  final plan = CsvIo.parse(text);
  if (!context.mounted) return;
  await showAppSheet(context, _CsvPreview(plan: plan));
}

class _CsvPreview extends StatefulWidget {
  const _CsvPreview({required this.plan});
  final CsvImport plan;

  @override
  State<_CsvPreview> createState() => _CsvPreviewState();
}

class _CsvPreviewState extends State<_CsvPreview> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final plan = widget.plan;
    final f = DateFormat('d MMM, h:mm a');
    return SheetScaffold(
      title: 'Import from CSV',
      action: PrimaryButton(
        label: _busy ? 'Importing…' : 'Import ${plan.rows.length} rows',
        icon: Icons.download_done_rounded,
        onTap: plan.rows.isEmpty || _busy
            ? null
            : () async {
                setState(() => _busy = true);
                final msg = await CsvIo.apply(AppScope.read(context), plan);
                if (context.mounted) {
                  Navigator.pop(context);
                  toast(context, msg);
                }
              },
      ),
      children: [
        Text(
          '${plan.rows.length} rows ready · spent ${rupees(plan.spent)} · received ${rupees(plan.received)}',
          style: ts(14, 700, p.text),
        ),
        const SizedBox(height: 4),
        Text('Only adds. Anything already in Hisaab is skipped.', style: ts(12.5, 500, p.textDim)),
        if (plan.splitSkipped > 0)
          Text(
            '${plan.splitSkipped} split / loan rows from an older export are left out (splitting was removed).',
            style: ts(12.5, 500, p.textDim, height: 1.4),
          ),
        if (plan.errors.isNotEmpty) ...[
          const FieldLabel('Skipped lines'),
          for (final e in plan.errors.take(12)) Text('• $e', style: ts(12.5, 600, p.coral, height: 1.4)),
          if (plan.errors.length > 12) Text('…and ${plan.errors.length - 12} more', style: ts(12, 600, p.coral)),
        ],
        if (plan.rows.isNotEmpty) ...[
          const FieldLabel('First rows'),
          for (final r in plan.rows.take(8))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${f.format(r.at)} · ${r.type} · ${r.name.isEmpty ? r.category : r.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ts(13, 600, p.text),
                    ),
                  ),
                  Text(rupees(r.paise), style: ts(13, 750, p.text, tabular: true)),
                ],
              ),
            ),
        ],
        const SizedBox(height: 8),
      ],
    );
  }
}

class DataPage extends StatefulWidget {
  const DataPage({super.key});

  @override
  State<DataPage> createState() => _DataPageState();
}

class _DataPageState extends State<DataPage> {
  List<File> _copies = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Backup.list().then((f) {
      if (mounted) setState(() => _copies = f);
    });
  }

  Future<void> _run(Future<void> Function() job) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await job();
    } catch (_) {
      if (mounted) toast(context, 'Could not finish that. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final now = s.now();
    final saved = s.lastSavedBackup;
    final stale = saved == null || now.difference(saved).inDays >= 14;
    final cur = s.currentPeriod;

    Widget action(IconData icon, String title, String sub, VoidCallback onTap, {Color? c}) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Pressable(
        scale: .98,
        onTap: _busy ? null : onTap,
        child: Panel(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              IconBubble(icon: icon, color: c ?? p.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: ts(15, 700, p.text)),
                    Text(sub, style: ts(12.5, 500, p.textDim, height: 1.35)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: p.textFaint),
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Data & backup')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          FadeSlideIn(
            child: Panel(
              color: (stale ? p.amber : p.mint).withValues(alpha: .08),
              child: Row(
                children: [
                  Icon(stale ? Icons.cloud_off_rounded : Icons.cloud_done_rounded, color: stale ? p.amber : p.mint),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Saved off this phone: ${_ago(saved, now)}', style: ts(14, 750, p.text)),
                        Text(
                          'Automatic copy on phone: ${_ago(s.lastAutoBackup, now)}',
                          style: ts(12.5, 600, p.textDim),
                        ),
                        if (stale)
                          Text(
                            'Save a backup to Drive so losing the phone never means losing your ledger.',
                            style: ts(12.5, 600, p.amber, height: 1.35),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          const SectionTitle('Backup'),
          action(
            Icons.backup_rounded,
            'Save backup',
            'A full copy (every entry and every past version). Pick Google Drive or Files.',
            () => _run(() async {
              await Backup.saveOffPhone(s);
            }),
          ),
          action(
            Icons.settings_backup_restore_rounded,
            'Restore from a file',
            'Bring back a saved backup. Your current data is kept in a safety copy first.',
            () => _run(() => restoreFromFile(context)),
            c: p.amber,
          ),
          if (_copies.isNotEmpty) ...[
            const FieldLabel('Automatic copies on this phone (last 14 days)'),
            for (final f in _copies.take(5))
              Pressable(
                onTap: () => _run(() => restoreFromFile(context, path: f.path)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  child: Row(
                    children: [
                      Icon(Icons.history_rounded, size: 18, color: p.textDim),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          DateFormat('EEE d MMM, h:mm a').format(f.lastModifiedSync()),
                          style: ts(13.5, 600, p.text),
                        ),
                      ),
                      Text('${(f.lengthSync() / 1024).ceil()} KB', style: ts(12, 600, p.textFaint)),
                    ],
                  ),
                ),
              ),
          ],
          const SizedBox(height: 14),
          const SectionTitle('Export'),
          action(
            Icons.table_chart_rounded,
            'Export to Excel / Sheets (CSV)',
            'Every spend, income and saving with date, time, category and app. Imports back as is.',
            () => _run(() => CsvIo.export(s)),
            c: p.sky,
          ),
          action(
            Icons.picture_as_pdf_rounded,
            'PDF statement · ${cur.label}',
            'Summary, where it went and every entry',
            () => _run(() => Exporter.pdf(s, cur)),
            c: p.coral,
          ),
          action(
            Icons.picture_as_pdf_outlined,
            'PDF statement · ${cur.shift(-1, s.profile.salaryDay).label}',
            'The month before',
            () => _run(() => Exporter.pdf(s, cur.shift(-1, s.profile.salaryDay))),
            c: p.coral,
          ),
          const SizedBox(height: 14),
          const SectionTitle('Import'),
          action(
            Icons.description_rounded,
            'Get the sample CSV',
            'Headers and one example of every kind of row. Fill it in Excel / Sheets, then import.',
            () => _run(CsvIo.shareSample),
            c: p.textDim,
          ),
          action(
            Icons.upload_file_rounded,
            'Import from CSV',
            'Adds rows from a filled sample or an export. Rows already in Hisaab are skipped.',
            () => _run(() => _importCsv(context)),
            c: p.accent,
          ),
          const SizedBox(height: 14),
          const SectionTitle('Start fresh'),
          action(
            Icons.restart_alt_rounded,
            'Close a month',
            s.periodToClose == null
                ? 'Nothing to close right now. You will be asked when a month ends.'
                : '${s.periodToClose!.label} is over. See the recap and close it.',
            () {
              final pc = s.periodToClose;
              if (pc == null) {
                toast(context, 'Nothing to close yet');
              } else {
                showClosePeriod(context, pc);
              }
            },
            c: p.violet,
          ),
          const SizedBox(height: 14),
          Text(
            'Ledger rules: entries are never deleted or overwritten (edits keep history, void keeps a crossed-out line). '
            'Every update is signed with the same key and only adds to your data; before any upgrade a safety copy is made.',
            style: ts(12, 500, p.textFaint, height: 1.45),
          ),
        ],
      ),
    );
  }
}
