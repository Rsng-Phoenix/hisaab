// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';

/// Placeholder until the People update (lend, borrow, split, net balances, share).
class ComingScreen extends StatelessWidget {
  const ComingScreen({super.key, required this.title, required this.icon, required this.points});
  final String title;
  final IconData icon;
  final List<(IconData, String)> points;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 120),
        children: [
          Text(title, style: ts(26, 800, p.text)),
          const SizedBox(height: 28),
          FadeSlideIn(
            child: Center(
              child: Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(color: p.mintSoft, borderRadius: BorderRadius.circular(28)),
                child: Icon(icon, size: 42, color: p.mint),
              ),
            ),
          ),
          const SizedBox(height: 18),
          FadeSlideIn(
            index: 1,
            child: Text('Coming in the next update', textAlign: TextAlign.center, style: ts(17, 750, p.text)),
          ),
          const SizedBox(height: 18),
          for (var i = 0; i < points.length; i++)
            FadeSlideIn(
              index: i + 2,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Panel(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Icon(points[i].$1, color: p.textDim, size: 20),
                      const SizedBox(width: 12),
                      Expanded(child: Text(points[i].$2, style: ts(14, 600, p.text))),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class PeopleScreen extends StatelessWidget {
  const PeopleScreen({super.key});

  @override
  Widget build(BuildContext context) => const ComingScreen(
    title: 'People',
    icon: Icons.people_alt_rounded,
    points: [
      (Icons.call_made_rounded, 'Money you lent and borrowed, per person'),
      (Icons.call_split_rounded, 'Splits — equal, exact or %, paid by you or them'),
      (Icons.balance_rounded, 'Net balance: you get ₹8,000, you owe ₹2,000 → you get ₹6,000'),
      (Icons.ios_share_rounded, 'Share what they owe and why, with a UPI QR'),
    ],
  );
}
