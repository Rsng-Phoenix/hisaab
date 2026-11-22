// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import 'budget_tab.dart';
import 'goals_tab.dart';
import 'income_tab.dart';
import 'upcoming_tab.dart';

/// Plan: Upcoming payments · Budget (monthly plan) · Goals · Income.
class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key});

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  int _tab = 0;
  int _dir = 1;
  static const _tabs = ['Upcoming', 'Budget', 'Goals', 'Income'];

  void _go(int i) {
    if (i == _tab) return;
    HapticFeedback.selectionClick();
    setState(() {
      _dir = i > _tab ? 1 : -1;
      _tab = i;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final body = switch (_tab) {
      0 => const UpcomingTab(),
      1 => const BudgetTab(),
      2 => const GoalsTab(),
      _ => const IncomeTab(),
    };
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
            child: Row(children: [Text('Plan', style: ts(26, 800, p.text))]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentSwitch(labels: _tabs, index: _tab, onChanged: _go, solidThumb: true, height: 44),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: context.motion(280),
              switchInCurve: Curves.easeOutCubic,
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                  position: Tween(begin: Offset(.06 * _dir, 0), end: Offset.zero).animate(a),
                  child: child,
                ),
              ),
              child: KeyedSubtree(key: ValueKey(_tab), child: body),
            ),
          ),
        ],
      ),
    );
  }
}
