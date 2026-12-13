// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/money.dart';
import '../../data/sms_record.dart';
import '../../data/sms_senders.dart';
import '../../services/island.dart';
import '../../services/native.dart';
import '../../services/sms_notify.dart';
import '../../state/app_state.dart';
import '../../state/sms_intake.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// Settings > Bank SMS: the switch, the Android permission, catching up past SMS, and SMS from
/// senders Hisaab doesn't know yet.
class SmsPage extends StatefulWidget {
  const SmsPage({super.key});

  @override
  State<SmsPage> createState() => _SmsPageState();
}

class _SmsPageState extends State<SmsPage> with WidgetsBindingObserver {
  String _permission = 'ask';
  List<SmsRecord> _waiting = const [];
  int _range = 0; // index into _ranges
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back from Android's App info page: the permission may have changed there.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final state = AppScope.read(context);
    final perm = await NativeBridge.smsPermission();
    final waiting = await state.smsWaiting();
    if (!mounted) return;
    setState(() {
      _permission = perm;
      _waiting = waiting;
    });
  }

  Future<void> _turn(bool on) async {
    final s = AppScope.read(context);
    if (!on) {
      await s.setSmsOn(false);
      await NativeBridge.setSmsEnabled(false);
      return;
    }
    final perm = await NativeBridge.requestSmsPermission();
    if (!mounted) return;
    setState(() => _permission = perm);
    if (perm != 'granted') {
      toast(context, 'Android needs your OK first. Steps below.');
      return;
    }
    await s.setSmsOn(true);
    await NativeBridge.setSmsEnabled(true);
    if (mounted) toast(context, 'Bank SMS on. New bank payments will be added as they arrive.');
  }

  List<(String, DateTime)> _ranges(AppState s) {
    final now = s.now();
    return [
      ('This month', s.currentPeriod.start),
      ('Last 7 days', now.subtract(const Duration(days: 7))),
      ('Last 30 days', now.subtract(const Duration(days: 30))),
    ];
  }

  Future<void> _catchUp(AppState s) async {
    setState(() => _busy = true);
    final since = _ranges(s)[_range].$2;
    final rows = await s.smsCatchUp(await NativeBridge.readSms(since));
    if (!mounted) return;
    setState(() => _busy = false);
    if (rows.isEmpty) {
      toast(context, 'No new bank payments since ${DateFormat('d MMM').format(since)}');
      return;
    }
    final added = await showAppSheet<int>(context, _CatchUpSheet(rows: rows));
    if (added != null && mounted) toast(context, added == 1 ? 'Added 1 payment' : 'Added $added payments');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final granted = _permission == 'granted';
    final on = s.smsOn && granted;
    return Scaffold(
      appBar: AppBar(title: const Text('Bank SMS')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          FadeSlideIn(
            child: SwitchRow(
              title: 'Read bank SMS',
              sub: on ? 'Bank payments are added as the SMS arrives' : 'Off: Hisaab reads no SMS',
              value: on,
              onChanged: _turn,
            ),
          ),
          if (!granted && (s.smsOn || _permission == 'blocked')) ...[
            const SizedBox(height: 12),
            _PermissionHelp(blocked: _permission == 'blocked'),
          ],
          AnimatedSize(
            duration: context.motion(260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !on
                ? const SizedBox(width: double.infinity)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final ok = await SmsNotify.preview(s, 25000);
                          if (context.mounted && !ok) toast(context, 'Notifications are off for Hisaab');
                        },
                        icon: const Icon(Icons.notifications_active_rounded),
                        label: const Text('Preview the popup'),
                      ),
                      const SizedBox(height: 18),
                      const _IslandSettings(),
                      if (_waiting.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        const SectionTitle('Looks like a payment?'),
                        for (final r in _waiting)
                          _WaitingCard(
                            record: r,
                            onAdd: (trust) async {
                              await s.smsApprove(r, trustSender: trust);
                              await _refresh();
                            },
                            onIgnore: () async {
                              await s.smsIgnore(r);
                              await _refresh();
                            },
                          ),
                      ],
                      const SizedBox(height: 18),
                      const SectionTitle('Catch up past SMS'),
                      Text(
                        'Finds bank payments that are not in Hisaab yet. Ones you already typed in, and transfers '
                        'between your own accounts, start unticked.',
                        style: ts(12.5, 500, p.textDim, height: 1.4),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (var i = 0; i < 3; i++)
                            PillChip(
                              dense: true,
                              label: _ranges(s)[i].$1,
                              selected: _range == i,
                              onTap: () => setState(() => _range = i),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      PrimaryButton(
                        label: _busy ? 'Reading SMS…' : 'Find past payments',
                        icon: Icons.manage_search_rounded,
                        onTap: _busy ? null : () => _catchUp(s),
                      ),
                      const SizedBox(height: 18),
                      const SectionTitle('Trusted senders'),
                      Text(
                        '${knownBankSenders.values.toSet().length} banks and payment apps are trusted out of the box. '
                        'Shops that text "Rs.500 credited" offers are never trusted.',
                        style: ts(12.5, 500, p.textDim, height: 1.4),
                      ),
                      if (s.smsTrusted.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final code in s.smsTrusted)
                              PillChip(dense: true, label: '$code  ✕', onTap: () => s.setSenderTrusted(code, false)),
                          ],
                        ),
                      ],
                    ],
                  ),
          ),
          const SizedBox(height: 18),
          Text(
            'Hisaab reads only SMS from banks, on this phone, and sends nothing anywhere. It wakes only when an SMS '
            'arrives, so it uses no battery while waiting. A bank SMS does not say which UPI app paid, so these '
            'payments show as UPI.',
            style: ts(12, 500, p.textFaint, height: 1.4),
          ),
        ],
      ),
    );
  }
}

/// Android 15+ blocks SMS for apps not installed from a store until "Allow restricted settings".
class _PermissionHelp extends StatelessWidget {
  const _PermissionHelp({required this.blocked});
  final bool blocked;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final steps = [
      'Tap Open App info below.',
      'If you see ⋮ at the top right, tap it, then Allow restricted settings.',
      'Open Permissions, then SMS, and choose Allow.',
      'Come back here and turn on Read bank SMS.',
    ];
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.lock_outline_rounded, size: 18, color: p.amber),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  blocked ? 'Android is blocking SMS for Hisaab' : 'Hisaab needs SMS permission',
                  style: ts(14.5, 750, p.text),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 20, child: Text('${i + 1}.', style: ts(13, 750, p.amber))),
                  Expanded(child: Text(steps[i], style: ts(13, 550, p.textDim, height: 1.35))),
                ],
              ),
            ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: NativeBridge.openAppSettings,
            icon: const Icon(Icons.open_in_new_rounded),
            label: const Text('Open App info'),
          ),
        ],
      ),
    );
  }
}

class _WaitingCard extends StatelessWidget {
  const _WaitingCard({required this.record, required this.onAdd, required this.onIgnore});
  final SmsRecord record;
  final void Function(bool trustSender) onAdd;
  final VoidCallback onIgnore;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Panel(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${record.sender} · ${DateFormat('d MMM, h:mm a').format(record.at)}',
                    style: ts(13, 700, p.textDim),
                  ),
                ),
                Text(
                  '${record.debit ? '−' : '+'}${rupees(record.paise)}',
                  style: ts(15, 800, record.debit ? p.coral : p.mint, tabular: true),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              record.body ?? '',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: ts(12.5, 500, p.textFaint, height: 1.35),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                PillChip(dense: true, label: 'Add', icon: Icons.add_rounded, onTap: () => onAdd(false)),
                PillChip(dense: true, label: 'Add & trust ${record.sender}', onTap: () => onAdd(true)),
                PillChip(dense: true, label: 'Ignore', onTap: onIgnore),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Past bank SMS with ticks; "Add N" saves the ticked ones through the normal SMS rules.
class _CatchUpSheet extends StatefulWidget {
  const _CatchUpSheet({required this.rows});
  final List<SmsCandidate> rows;

  @override
  State<_CatchUpSheet> createState() => _CatchUpSheetState();
}

class _CatchUpSheetState extends State<_CatchUpSheet> {
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final p = context.pal;
    final picked = widget.rows.where((r) => r.selected).length;
    final time = DateFormat('d MMM, h:mm a');
    return SheetScaffold(
      title: 'Past bank payments',
      fixed: true,
      action: PrimaryButton(
        label: _saving ? 'Adding…' : (picked == 0 ? 'Tick what to add' : 'Add $picked'),
        onTap: picked == 0 || _saving
            ? null
            : () async {
                setState(() => _saving = true);
                final n = await s.smsAddPicked(widget.rows);
                if (context.mounted) Navigator.pop(context, n);
              },
      ),
      children: [
        for (final r in widget.rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Pressable(
              scale: .99,
              onTap: () => setState(() => r.selected = !r.selected),
              child: Panel(
                padding: const EdgeInsets.fromLTRB(6, 10, 14, 10),
                child: Row(
                  children: [
                    Checkbox(value: r.selected, onChanged: (v) => setState(() => r.selected = v ?? false)),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14.5, 700, p.text)),
                          Text(
                            r.self
                                ? 'Between your accounts · not counted'
                                : r.match != null
                                ? 'You already added ${rupees(r.match!.paise)} · ${r.match!.title}'
                                : '${bankLabel(r.code)} · ${time.format(r.at)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ts(12, 550, r.self || r.match != null ? p.amber : p.textDim),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${r.txn.isDebit ? '−' : '+'}${rupees(r.txn.paise)}',
                      style: ts(14.5, 800, r.txn.isDebit ? p.coral : p.mint, tabular: true),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Live in status bar (Android 16+): the optional short Live Update after each bank SMS. On phones
/// that show Live Updates in their island (vivo Origin Island on some builds) it shows there.
class _IslandSettings extends StatefulWidget {
  const _IslandSettings();

  @override
  State<_IslandSettings> createState() => _IslandSettingsState();
}

class _IslandSettingsState extends State<_IslandSettings> with WidgetsBindingObserver {
  bool? _supported;
  bool _allowed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from the phone's settings: the switch there may have changed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final sup = await NativeIsland.supported();
    final ok = sup && await NativeIsland.allowed();
    if (!mounted) return;
    setState(() {
      _supported = sup;
      _allowed = ok;
    });
  }

  String _secs(int s) => s < 60 ? '${s}s' : '${s ~/ 60} min';

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final prefs = s.islandPrefs;
    if (_supported == false) {
      return Text('Live in status bar needs Android 16 or newer.', style: ts(12.5, 500, p.textFaint));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Live in status bar'),
        SwitchRow(
          title: 'Show it live (island)',
          sub:
              'After each bank SMS: amount and what is left today as a live chip. Phones with an '
              'island (like Origin Island) show it there.',
          value: prefs.on,
          onChanged: (v) => s.setIsland(on: v),
        ),
        if (prefs.on) ...[
          const SizedBox(height: 10),
          Text('Goes away after', style: ts(12.5, 600, p.textDim)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in IslandPrefs.choices)
                PillChip(
                  dense: true,
                  label: _secs(c),
                  selected: prefs.seconds == c,
                  onTap: () => s.setIsland(seconds: c),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (!_allowed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Your phone is not letting Hisaab show live notes yet. Turn on "Live notifications" '
                '(or "Live updates") for Hisaab.',
                style: ts(12.5, 600, p.amber, height: 1.4),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: NativeIsland.openSettings,
                  child: Text(_allowed ? 'Phone settings' : 'Allow it'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    final pic = s.picture(s.currentPeriod);
                    final budget = pic.todayAllowance;
                    final left = pic.todayLeft - 25000;
                    NativeIsland.show(
                      id: 7401,
                      title: '₹250 · Sample shop',
                      text: budget <= 0
                          ? 'Preview'
                          : 'Preview: ${rupees(left.abs())} ${left < 0 ? 'over' : 'left'} today',
                      chip: budget <= 0 ? '−₹250' : rupeesShort(left),
                      used: budget <= 0 ? 0 : (budget - left) / budget,
                      over: left < 0,
                      seconds: prefs.seconds,
                    );
                  },
                  child: const Text('Try it'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
