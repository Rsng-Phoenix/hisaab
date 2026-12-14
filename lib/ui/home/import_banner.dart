// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import '../../data/money.dart';
import '../../services/importer.dart';
import '../../state/app_state.dart';
import '../../state/splits.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import '../widgets/effects.dart';

/// Shows an "Import ready" card when a Hisaab import file is waiting in the app's folder.
/// Checks again whenever the app comes back to the front.
class ImportBanner extends StatefulWidget {
  const ImportBanner({super.key});

  @override
  State<ImportBanner> createState() => _ImportBannerState();
}

class _ImportBannerState extends State<ImportBanner> with WidgetsBindingObserver {
  List<ImportFile> _files = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scan();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _scan();
  }

  Future<void> _scan() async {
    final f = await Importer.pending();
    if (mounted) setState(() => _files = f);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return AnimatedSize(
      duration: context.motion(300),
      curve: Curves.easeOutCubic,
      child: _files.isEmpty
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Pressable(
                onTap: () async {
                  await showAppSheet(context, _ImportSheet(file: _files.first));
                  _scan();
                },
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: p.accentSoft,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.download_for_offline_rounded, color: p.accent),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Import ready', style: ts(14.5, 750, p.text)),
                            Text(
                              _files.first.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ts(12.5, 600, p.textDim),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: p.text),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

class _ImportSheet extends StatefulWidget {
  const _ImportSheet({required this.file});
  final ImportFile file;

  @override
  State<_ImportSheet> createState() => _ImportSheetState();
}

class _ImportSheetState extends State<_ImportSheet> {
  bool _busy = false;

  /// Split section: name in the file -> your person's id (null = add as new).
  late final Map<String, String?> _names = {
    for (final n in widget.file.split?.names ?? const <String>[]) n: AppScope.read(context).guessPerson(n)?.id,
  };

  Future<void> _pickPerson(String name) async {
    final s = AppScope.read(context);
    final picked = await showAppSheet<String>(
      context,
      SheetScaffold(
        title: '$name is…',
        children: [
          for (final x in s.people) ListTile(title: Text(x.name), onTap: () => Navigator.pop(context, x.id)),
          ListTile(title: Text('Someone new: $name'), onTap: () => Navigator.pop(context, '')),
        ],
      ),
    );
    if (picked != null) setState(() => _names[name] = picked.isEmpty ? null : picked);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final f = widget.file;
    final s = AppScope.read(context);

    Widget row(String left, String right, {Color? c}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(left, style: ts(13.5, 600, p.text))),
          const SizedBox(width: 8),
          Text(right, style: ts(13.5, 750, c ?? p.text, tabular: true)),
        ],
      ),
    );

    final pr = f.profile, pl = f.plan;
    return SheetScaffold(
      title: 'Import',
      action: PrimaryButton(
        label: _busy ? 'Importing…' : 'Import into Hisaab',
        icon: Icons.download_done_rounded,
        onTap: _busy
            ? null
            : () async {
                setState(() => _busy = true);
                Haptics.mediumImpact();
                final msg = await Importer.apply(s, f, names: _names);
                if (context.mounted) {
                  Navigator.pop(context);
                  toast(context, msg);
                }
              },
      ),
      children: [
        Text(f.label, style: ts(15, 750, p.text)),
        const SizedBox(height: 4),
        Text(
          'Only adds. Anything already in Hisaab is skipped; nothing is changed or deleted.',
          style: ts(12.5, 500, p.textDim, height: 1.4),
        ),
        if (pr != null || pl != null) ...[
          const FieldLabel('Settings'),
          if (pr?['salaryDay'] != null) row('Salary day', 'day ${pr!['salaryDay']}'),
          if (pr?['monthlyPaise'] != null) row('Monthly in hand', rupees(pr!['monthlyPaise'] as int)),
          if (pl?['salary'] != null) row('Salary breakdown', '${(pl!['salary'] as List).length} lines'),
          if (pl?['startBalance'] != null) row('Money you have now', rupees(pl!['startBalance'] as int), c: p.mint),
        ],
        if (f.split case final sp?) ...[
          FieldLabel('Split group · ${sp.name}'),
          row('Bills', '${sp.bills.where((b) => b['deleted'] != true).length}'),
          row('Payments between people', '${sp.pays.length}'),
          const FieldLabel('Who is who (tap to change)'),
          for (final n in sp.names)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(child: Text(n, style: ts(13.5, 600, p.text))),
                  PillChip(
                    dense: true,
                    dropdown: true,
                    selected: _names[n] != null,
                    label: _names[n] == null ? 'New person' : s.nameOf(_names[n]!),
                    onTap: () => _pickPerson(n),
                  ),
                ],
              ),
            ),
          const FieldLabel('With you, in this group'),
          for (final e in sp.withYou().entries.where((e) => e.value != 0))
            row(
              e.value > 0 ? '${e.key} owes you' : 'You owe ${e.key}',
              rupees(e.value.abs()),
              c: e.value > 0 ? p.mint : p.amber,
            ),
        ],
        if (f.plans.isNotEmpty) ...[
          const FieldLabel('Bills, subscriptions & deposits'),
          for (final x in f.plans) row(x['name'] as String, rupees(x['paise'] as int)),
        ],
        const SizedBox(height: 8),
      ],
    );
  }
}
