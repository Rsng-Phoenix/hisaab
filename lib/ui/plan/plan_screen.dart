// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import '../people/people_screen.dart' show ComingScreen;

class PlanScreen extends StatelessWidget {
  const PlanScreen({super.key});

  @override
  Widget build(BuildContext context) => const ComingScreen(
    title: 'Plan',
    icon: Icons.event_note_rounded,
    points: [
      (Icons.upcoming_rounded, 'Upcoming: renewals, reminders and money owed to you'),
      (Icons.autorenew_rounded, 'Subscriptions — prepaid months show as Covered ✓'),
      (Icons.account_balance_wallet_rounded, 'Full salary breakdown: gross → deductions → in hand'),
      (Icons.savings_rounded, 'Budgets per category and savings goals'),
      (Icons.restart_alt_rounded, 'Close a period and start fresh — old periods stay in the ledger'),
    ],
  );
}
