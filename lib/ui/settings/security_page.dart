// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

import '../../services/native.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// Asks for fingerprint / face / screen lock. True when the person passed (or the phone has no lock set up).
Future<bool> unlockNow(String reason) async {
  final auth = LocalAuthentication();
  try {
    if (!await auth.isDeviceSupported()) return true;
    return await auth.authenticate(localizedReason: reason, persistAcrossBackgrounding: true);
  } catch (_) {
    return false;
  }
}

class SecurityPage extends StatelessWidget {
  const SecurityPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    const delays = [(0, 'Right away'), (60, 'After 1 minute'), (300, 'After 5 minutes'), (1800, 'After 30 minutes')];
    return Scaffold(
      appBar: AppBar(title: const Text('Security')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          FadeSlideIn(
            child: SwitchRow(
              title: 'App lock',
              sub: 'Fingerprint, face or your screen lock to open Hisaab',
              value: s.lockOn,
              onChanged: (v) async {
                // Prove it works before turning it on, so nobody locks themselves out.
                if (v && !await unlockNow('Turn on app lock for Hisaab')) {
                  if (context.mounted) toast(context, 'App lock not turned on');
                  return;
                }
                await s.setSetting('sec.lock', v ? '1' : '0');
              },
            ),
          ),
          if (s.lockOn) ...[
            const FieldLabel('Lock again when you leave Hisaab'),
            for (final d in delays)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: PillChip(
                  label: d.$2,
                  selected: s.lockAfterSeconds == d.$1,
                  onTap: () => s.setSetting('sec.lockAfter', '${d.$1}'),
                ),
              ),
          ],
          const SizedBox(height: 14),
          FadeSlideIn(
            index: 1,
            child: SwitchRow(
              title: 'Hide in recent apps',
              sub: 'Blank preview in the app switcher and no screenshots inside Hisaab',
              value: s.hideInRecents,
              onChanged: (v) async {
                await s.setSetting('sec.hide', v ? '1' : '0');
                await NativeBridge.secure(v);
              },
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Everything stays on this phone. Hisaab has no account and sends your data nowhere.',
            style: ts(12.5, 500, p.textFaint, height: 1.4),
          ),
        ],
      ),
    );
  }
}
