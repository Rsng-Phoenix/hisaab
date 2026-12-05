// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/money.dart';
import '../state/app_state.dart';
import '../theme/palette.dart';
import '../theme/theme.dart';
import 'package:quick_actions/quick_actions.dart';

import '../services/native.dart';
import 'activity/activity_screen.dart';
import 'people/deal_sheet.dart';
import 'qr/qr_screen.dart';
import 'entry/entry_sheet.dart';
import 'home/home_screen.dart';
import 'people/people_screen.dart';
import 'plan/plan_screen.dart';
import 'settings/sms_page.dart';
import 'widgets/common.dart';
import 'widgets/effects.dart';

/// Main frame: four tabs and the big + in the middle of a floating glass bar.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with SingleTickerProviderStateMixin {
  int _tab = 0;
  late final AnimationController _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 280))
    ..value = 1;

  final _quick = const QuickActions();

  /// Kept from initState so dispose never has to look up the tree.
  late final ValueNotifier<String?> _celebrations;

  @override
  void initState() {
    super.initState();
    // Long-press the app icon: zero-battery shortcuts (Android shows them from the launcher).
    _quick.initialize(_launch).catchError((_) {});
    _quick
        .setShortcutItems(const [
          ShortcutItem(type: 'add', localizedTitle: 'Add spend', icon: 'ic_launcher_monochrome'),
          ShortcutItem(type: 'split', localizedTitle: 'Split a bill', icon: 'ic_launcher_monochrome'),
          ShortcutItem(type: 'qr', localizedTitle: 'My UPI QR', icon: 'ic_launcher_monochrome'),
        ])
        .catchError((_) {}); // not every launcher supports shortcuts
    // The Quick Settings tile ("+ Hisaab") opens the app with an action.
    NativeBridge.onLaunchAction(_launch);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final a = await NativeBridge.takeLaunchAction();
      if (a != null) _launch(a);
    });
    _celebrations = AppScope.read(context).celebration..addListener(_celebrate);
  }

  /// Goal reached / month within budget: a small burst plus a line saying why.
  void _celebrate() {
    final msg = _celebrations.value;
    if (msg == null || !mounted) return;
    _celebrations.value = null;
    celebrate(context);
    toast(context, msg);
  }

  void _launch(String action) {
    if (!mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    switch (action) {
      case 'add':
        _add();
      case 'split':
        showDealSheet(context, mode: DealMode.expense);
      case 'qr':
        showUpiQr(context);
      case 'sms':
        Navigator.push(context, MaterialPageRoute(builder: (_) => const SmsPage()));
      default:
        if (action.startsWith('entry:')) _whatFor(action.substring(6));
    }
  }

  /// "What for?" on a bank SMS popup: the entry opens for a category / name / note.
  Future<void> _whatFor(String gid) async {
    final state = AppScope.read(context);
    final e = state.entries.where((x) => x.gid == gid && !x.voided).firstOrNull;
    if (e == null) {
      toast(context, 'That payment was removed');
      return;
    }
    final saved = await showEntrySheet(context, editing: e);
    if (saved != null && mounted) toast(context, 'Saved · ${saved.title}');
  }

  @override
  void dispose() {
    _fade.dispose();
    _celebrations.removeListener(_celebrate);
    super.dispose();
  }

  void _go(int i) {
    if (i == _tab) return;
    setState(() => _tab = i);
    if (context.motion(1) == Duration.zero) return;
    _fade.forward(from: 0);
  }

  Future<void> _add() async {
    Haptics.lightImpact();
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
        // Glow (and aurora) behind every main tab.
        child: AmbientBackground(
          child: IndexedStack(index: _tab, children: pages),
        ),
      ),
      bottomNavigationBar: _GlassNav(tab: _tab, onTab: _go, onAdd: _add, onAddLong: () => showUpiQr(context)),
    );
  }
}

/// Frosted-glass bottom bar. A glass pill slides between tabs like liquid: the leading edge
/// races ahead and the trailing edge catches up. The picked icon does a small hop.
class _GlassNav extends StatefulWidget {
  const _GlassNav({required this.tab, required this.onTab, required this.onAdd, required this.onAddLong});
  final int tab;
  final ValueChanged<int> onTab;
  final VoidCallback onAdd;
  final VoidCallback onAddLong;

  @override
  State<_GlassNav> createState() => _GlassNavState();
}

class _GlassNavState extends State<_GlassNav> with SingleTickerProviderStateMixin {
  // Five equal slots: Home, Activity, [+], People, Plan.
  static const _slotOf = [0, 1, 3, 4];
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520))
    ..value = 1;
  late double _from = _slotOf[widget.tab].toDouble();
  late double _to = _from;

  @override
  void didUpdateWidget(_GlassNav old) {
    super.didUpdateWidget(old);
    if (old.tab == widget.tab) return;
    // Start from wherever the pill is right now, so quick taps chain smoothly.
    final (a, b) = _edges();
    _from = (a + b) / 2;
    _to = _slotOf[widget.tab].toDouble();
    if (context.motion(1) == Duration.zero) {
      _c.value = 1;
    } else {
      _c.forward(from: 0);
    }
  }

  /// Left and right edge positions (in slots) at the current animation value.
  (double, double) _edges() {
    final t = _c.value;
    final fast = Curves.easeOutCubic.transform(t);
    final slow = Curves.easeInOutCubic.transform(const Interval(.12, 1).transform(t));
    final lead = _from + (_to - _from) * fast;
    final trail = _from + (_to - _from) * slow;
    return lead < trail ? (lead, trail) : (trail, lead);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Container(
          height: 72,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? .35 : .08),
                blurRadius: 28,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: BackdropFilter(
              // Glass off: no blur, and the bar below is drawn solid.
              enabled: p.look.glass,
              filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      p.surface2.withValues(alpha: p.look.glass ? (dark ? .72 : .80) : 1),
                      p.surface.withValues(alpha: p.look.glass ? (dark ? .62 : .72) : 1),
                    ],
                  ),
                  border: Border.all(color: Colors.white.withValues(alpha: dark ? .08 : .55)),
                ),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final slot = box.maxWidth / 5;
                    return Stack(
                      children: [
                        AnimatedBuilder(
                          animation: _c,
                          builder: (_, _) {
                            final (a, b) = _edges();
                            const inset = 8.0;
                            return Positioned(
                              left: a * slot + inset,
                              width: (b - a) * slot + slot - inset * 2,
                              top: 8,
                              bottom: 8,
                              child: _GlassPill(dark: dark),
                            );
                          },
                        ),
                        Row(
                          children: [
                            _NavItem(
                              icon: Icons.space_dashboard_rounded,
                              label: 'Home',
                              on: widget.tab == 0,
                              onTap: () => widget.onTab(0),
                            ),
                            _NavItem(
                              icon: Icons.receipt_long_rounded,
                              label: 'Activity',
                              on: widget.tab == 1,
                              onTap: () => widget.onTab(1),
                            ),
                            Expanded(
                              child: Center(
                                child: _AddButton(onTap: widget.onAdd, onLongPress: widget.onAddLong),
                              ),
                            ),
                            _NavItem(
                              icon: Icons.people_alt_rounded,
                              label: 'People',
                              on: widget.tab == 2,
                              onTap: () => widget.onTab(2),
                            ),
                            _NavItem(
                              icon: Icons.event_note_rounded,
                              label: 'Plan',
                              on: widget.tab == 3,
                              onTap: () => widget.onTab(3),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassPill extends StatelessWidget {
  const _GlassPill({required this.dark});
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.accent.withValues(alpha: .26), p.accent.withValues(alpha: .08)],
        ),
        border: Border.all(color: p.accent.withValues(alpha: .35)),
        boxShadow: [BoxShadow(color: p.accent.withValues(alpha: .18), blurRadius: 18)],
      ),
      child: Align(
        alignment: Alignment.topCenter,
        // Thin highlight along the top edge sells the glass.
        child: Container(
          height: 1.2,
          margin: const EdgeInsets.symmetric(horizontal: 14),
          color: Colors.white.withValues(alpha: dark ? .25 : .7),
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap, required this.onLongPress});
  final VoidCallback onTap;
  final VoidCallback onLongPress; // hold + for your UPI QR

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Pressable(
      haptic: false,
      scale: .9,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        width: 56,
        height: 50,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [p.accent, Color.lerp(p.accent, p.sky, .45)!],
          ),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [BoxShadow(color: p.accent.withValues(alpha: .4), blurRadius: 16, offset: const Offset(0, 4))],
        ),
        child: Icon(Icons.add_rounded, color: p.onAccent, size: 30, semanticLabel: 'Add entry'),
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
            // Hop: up and a touch bigger, then settle, each time this tab gets picked.
            TweenAnimationBuilder<double>(
              key: ValueKey(on),
              tween: Tween(begin: 0, end: 1),
              duration: on ? context.motion(460) : Duration.zero,
              builder: (_, v, child) {
                final hop = on ? math.sin(math.pi * v) : 0.0;
                return Transform.translate(
                  offset: Offset(0, -5 * hop),
                  child: Transform.scale(scale: 1 + .14 * hop, child: child),
                );
              },
              child: AnimatedSwitcher(
                duration: context.motion(220),
                child: Icon(icon, key: ValueKey(on), size: 23, color: on ? p.accent : p.textDim),
              ),
            ),
            const SizedBox(height: 4),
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
