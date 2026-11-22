// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/money.dart';
import '../../data/people_models.dart';
import '../../services/importer.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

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
                    gradient: LinearGradient(colors: [p.mint.withValues(alpha: .20), p.sky.withValues(alpha: .10)]),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: p.mint.withValues(alpha: .45)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.download_for_offline_rounded, color: p.mint),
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

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final f = widget.file;
    final names = {for (final x in f.people) x['id'] as String: x['name'] as String, me: 'You'};
    final s = AppScope.read(context);
    String who(String id) => names[id] ?? s.nameOf(id);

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
                HapticFeedback.mediumImpact();
                final msg = await Importer.apply(s, f);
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
        if (f.people.isNotEmpty) ...[
          const FieldLabel('People'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final x in f.people) PillChip(dense: true, label: x['name'] as String)],
          ),
        ],
        if (f.groups.isNotEmpty) ...[
          const FieldLabel('Groups'),
          for (final g in f.groups) row(g['name'] as String, '${(g['members'] as List).length + 1} members'),
        ],
        if (f.plans.isNotEmpty) ...[
          const FieldLabel('Bills, subscriptions & deposits'),
          for (final x in f.plans)
            row(
              x['name'] as String,
              '${rupees(x['paise'] as int)}${(x['splitWith'] as List?)?.isNotEmpty == true ? ' ÷${(x['splitWith'] as List).length + 1}' : ''}',
            ),
        ],
        if (f.deals.isNotEmpty) ...[
          const FieldLabel('Balances'),
          for (final d in f.deals)
            Builder(
              builder: (_) {
                final payer = d['payer'] as String;
                final shares = (d['shares'] as Map<String, dynamic>).map((k, v) => MapEntry(k, v as int));
                final other = shares.keys.firstWhere((k) => k != payer, orElse: () => payer);
                final amt = shares[other] ?? (d['total'] as int);
                final theyOwe = payer == me;
                return row(
                  '${d['title']} · ${theyOwe ? '${who(other)} owes you' : 'you owe ${who(payer)}'}',
                  rupees(amt),
                  c: theyOwe ? p.mint : p.coral,
                );
              },
            ),
        ],
        const SizedBox(height: 8),
      ],
    );
  }
}
