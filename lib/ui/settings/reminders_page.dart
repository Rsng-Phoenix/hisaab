// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../logic/reminder_prefs.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// Settings > Reminders: when bills, plan endings and the daily nudge remind you.
class RemindersPage extends StatelessWidget {
  const RemindersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final r = s.reminderPrefs;
    final booked = s.reminderSpecs().where((x) => x.at.isAfter(s.now())).length;

    Future<void> save(ReminderPrefs next) => s.saveReminderPrefs(next);

    Future<void> pickTime(int current, ReminderPrefs Function(int) apply) async {
      final t = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
      );
      if (t != null) await save(apply(t.hour * 60 + t.minute));
    }

    Widget days(int selected, ReminderPrefs Function(int) apply) => Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final d in ReminderPrefs.dayChoices)
          PillChip(
            dense: true,
            label: d == 1 ? '1 day' : '$d days',
            selected: selected == d,
            onTap: () => save(apply(d)),
          ),
      ],
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Reminders')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          FadeSlideIn(
            child: SwitchRow(
              title: 'Reminders',
              sub: r.on ? '$booked booked on this phone' : 'Off: Hisaab sends no notifications',
              value: r.on,
              onChanged: (v) => save(r.copyWith(on: v)),
            ),
          ),
          AnimatedSize(
            duration: context.motion(260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !r.on
                ? const SizedBox(width: double.infinity)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const FieldLabel('Before a bill is due'),
                      days(r.billDays, (d) => r.copyWith(billDays: d)),
                      const SizedBox(height: 10),
                      SwitchRow(
                        title: 'On the due day too',
                        sub: 'A second reminder the day it is due',
                        value: r.dueDay,
                        onChanged: (v) => save(r.copyWith(dueDay: v)),
                      ),
                      const FieldLabel('Before a plan that won\'t renew ends'),
                      days(r.endDays, (d) => r.copyWith(endDays: d)),
                      const FieldLabel('Time'),
                      _TimeRow(
                        label: 'Bill reminders at',
                        minutes: r.minutes,
                        onTap: () => pickTime(r.minutes, (m) => r.copyWith(minutes: m)),
                      ),
                      const SizedBox(height: 14),
                      SwitchRow(
                        title: 'Log today\'s spends',
                        sub: 'An evening nudge, skipped on days you already logged something',
                        value: r.daily,
                        onChanged: (v) => save(r.copyWith(daily: v)),
                      ),
                      if (r.daily) ...[
                        const SizedBox(height: 8),
                        _TimeRow(
                          label: 'Nudge at',
                          minutes: r.dailyMinutes,
                          onTap: () => pickTime(r.dailyMinutes, (m) => r.copyWith(dailyMinutes: m)),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Text(
                        'Each bill can have its own setting: open it in Plan and change "Remind me".',
                        style: ts(12.5, 600, p.textDim, height: 1.4),
                      ),
                      const SizedBox(height: 18),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final ok = await s.reminders.test();
                          if (context.mounted) {
                            toast(
                              context,
                              ok ? 'Test sent. Check your notifications.' : 'Notifications are off for Hisaab',
                            );
                          }
                        },
                        icon: const Icon(Icons.notifications_active_rounded),
                        label: const Text('Send a test notification'),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 18),
          Text(
            'Each reminder is booked once with Android and fires once. Nothing runs in the background or repeats by itself; '
            'the list is rebuilt only when your bills or these settings change.',
            style: ts(12, 500, p.textFaint, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _TimeRow extends StatelessWidget {
  const _TimeRow({required this.label, required this.minutes, required this.onTap});
  final String label;
  final int minutes;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = DateFormat('h:mm a').format(atMinutes(DateTime(2000), minutes));
    return Pressable(
      onTap: onTap,
      child: Panel(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(Icons.schedule_rounded, size: 18, color: p.violet),
            const SizedBox(width: 10),
            Expanded(child: Text(label, style: ts(14, 650, p.text))),
            Text(t, style: ts(14.5, 750, p.violet, tabular: true)),
            Icon(Icons.chevron_right_rounded, color: p.textFaint),
          ],
        ),
      ),
    );
  }
}
