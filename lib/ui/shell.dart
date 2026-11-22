// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/money.dart';
import '../state/app_state.dart';
import '../theme/palette.dart';
import '../theme/theme.dart';
import 'activity/activity_screen.dart';
import 'entry/entry_sheet.dart';
import 'home/home_screen.dart';
import 'people/people_screen.dart';
import 'plan/plan_screen.dart';
import 'widgets/common.dart';

/// Main frame: four tabs and the big + in the middle of a floating bar.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with SingleTickerProviderStateMixin {
  int _tab = 0;
  late final AnimationController _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 280))
    ..value = 1;

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  void _go(int i) {
    if (i == _tab) return;
    setState(() => _tab = i);
    if (context.motion(1) == Duration.zero) return;
    _fade.forward(from: 0);
  }

  Future<void> _add() async {
    HapticFeedback.lightImpact();
    final state = AppScope.read(context);
    final saved = await showEntrySheet(context);
    if (saved == null || !mounted) return;
    // Gentle budget nudge when this entry pushes a category past 80% / 100% of its limit.
    var msg = 'Saved ${rupees(saved.paise)} · ${saved.title}';
    if (saved.kind == EntryKind.spent) {
      final b = state.budgetFor(saved.category, state.currentPeriod);
      if (b != null && b.ratio >= .8) {
        msg = b.ratio >= 1
            ? '${saved.category} is over its limit by ${rupees(b.spent - b.limit)}'
            : '${saved.category}: ${(b.ratio * 100).round()}% of ${rupees(b.limit)} used';
      }
    }
    toast(context, msg, action: 'Undo', onAction: () => state.setVoid(saved, true));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final pages = [
      HomeScreen(onSeeAll: () => _go(1), onPeople: () => _go(2)),
      const ActivityScreen(),
      const PeopleScreen(),
      const PlanScreen(),
    ];
    final a = CurvedAnimation(parent: _fade, curve: Curves.easeOutCubic);
    return Scaffold(
      extendBody: true,
      body: AnimatedBuilder(
        animation: a,
        builder: (_, child) => Opacity(
          opacity: .2 + .8 * a.value,
          child: Transform.scale(scale: .985 + .015 * a.value, child: child),
        ),
        child: IndexedStack(index: _tab, children: pages),
      ),
      bottomNavigationBar: DecoratedBox(
        // Soft fade so list content doesn't show around the floating bar.
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [p.bg.withValues(alpha: 0), p.bg.withValues(alpha: .92), p.bg],
            stops: const [0, .35, 1],
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 18, 14, 10),
            child: Container(
              height: 70,
              decoration: BoxDecoration(
                color: p.surface.withValues(alpha: .96),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: p.line),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? .28 : .07),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  _NavItem(icon: Icons.space_dashboard_rounded, label: 'Home', on: _tab == 0, onTap: () => _go(0)),
                  _NavItem(icon: Icons.receipt_long_rounded, label: 'Activity', on: _tab == 1, onTap: () => _go(1)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Pressable(
                      haptic: false,
                      scale: .9,
                      onTap: _add,
                      child: Container(
                        width: 58,
                        height: 50,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [p.mint, Color.lerp(p.mint, p.sky, .45)!],
                          ),
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: [
                            BoxShadow(color: p.mint.withValues(alpha: .4), blurRadius: 16, offset: const Offset(0, 4)),
                          ],
                        ),
                        child: Icon(Icons.add_rounded, color: p.onMint, size: 30, semanticLabel: 'Add entry'),
                      ),
                    ),
                  ),
                  _NavItem(icon: Icons.people_alt_rounded, label: 'People', on: _tab == 2, onTap: () => _go(2)),
                  _NavItem(icon: Icons.event_note_rounded, label: 'Plan', on: _tab == 3, onTap: () => _go(3)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.icon, required this.label, required this.on, required this.onTap});
  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Expanded(
      child: Pressable(
        onTap: onTap,
        scale: .9,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: context.motion(260),
              curve: Curves.easeOutBack,
              padding: EdgeInsets.symmetric(horizontal: on ? 16 : 8, vertical: 4),
              decoration: BoxDecoration(
                color: on ? p.mint.withValues(alpha: .14) : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 22, color: on ? p.mint : p.textDim),
            ),
            const SizedBox(height: 3),
            FittedBox(
              child: AnimatedDefaultTextStyle(
                duration: context.motion(200),
                style: ts(11, on ? 750 : 600, on ? p.text : p.textDim),
                child: Text(label, maxLines: 1),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
