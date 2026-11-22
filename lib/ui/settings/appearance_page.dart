// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../../theme/look.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// Settings > Appearance: light/dark, colour palette, background and effects.
class AppearancePage extends StatelessWidget {
  const AppearancePage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final look = s.look;
    final dark = Theme.of(context).brightness == Brightness.dark;
    Future<void> save(Look l) => s.saveLook(l);

    return Scaffold(
      appBar: AppBar(title: const Text('Appearance')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const FadeSlideIn(child: _Preview()),
          const FieldLabel('Mode'),
          Row(
            children: [
              for (final m in const [
                ('system', 'Phone', Icons.brightness_auto_rounded),
                ('dark', 'Dark', Icons.dark_mode_rounded),
                ('light', 'Light', Icons.light_mode_rounded),
              ]) ...[
                Expanded(
                  child: PillChip(
                    label: m.$2,
                    icon: m.$3,
                    selected: s.profile.themeMode == m.$1,
                    onTap: () => s.saveProfile(s.profile.copyWith(themeMode: m.$1)),
                  ),
                ),
                if (m.$1 != 'light') const SizedBox(width: 8),
              ],
            ],
          ),
          const FieldLabel('Colour'),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.25,
            children: [
              for (final a in Accent.values)
                _Swatch(
                  label: a.label,
                  color: dark ? a.dark : a.light,
                  selected: look.accent == a,
                  onTap: () => save(look.copyWith(accent: a)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Money colours stay the same in every palette: green is money in, red is money out.',
            style: ts(12, 600, p.textFaint, height: 1.4),
          ),
          const FieldLabel('Background'),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.9,
            children: [
              for (final b in Backdrop.values)
                _BackdropTile(
                  backdrop: b,
                  palette: Palette.build(Theme.of(context).brightness, look.copyWith(backdrop: b)),
                  selected: look.backdrop == b,
                  onTap: () => save(look.copyWith(backdrop: b)),
                ),
            ],
          ),
          if (!dark && look.backdrop == Backdrop.amoled)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('AMOLED black shows in dark mode.', style: ts(12, 600, p.textFaint)),
            ),
          const FieldLabel('Effects'),
          SwitchRow(
            title: 'Background glow',
            sub: 'A soft wash of your colour behind the main screens',
            value: look.glow,
            onChanged: (v) => save(look.copyWith(glow: v)),
          ),
          const SizedBox(height: 8),
          SwitchRow(
            title: 'Moving aurora',
            sub: 'The glow drifts slowly. Uses a little more battery',
            value: look.aurora,
            onChanged: (v) => save(look.copyWith(aurora: v, glow: v ? true : look.glow)),
          ),
          const SizedBox(height: 8),
          SwitchRow(
            title: 'Glass',
            sub: 'Frosted blur on the bottom bar and sheets',
            value: look.glass,
            onChanged: (v) => save(look.copyWith(glass: v)),
          ),
          const SizedBox(height: 8),
          SwitchRow(
            title: 'Celebrations',
            sub: 'A small burst when a goal is reached or a month ends within budget',
            value: look.celebrate,
            onChanged: (v) => save(look.copyWith(celebrate: v)),
          ),
          const SizedBox(height: 8),
          SwitchRow(
            title: 'Haptics',
            sub: 'Small taps you feel when you press and save',
            value: look.haptics,
            onChanged: (v) => save(look.copyWith(haptics: v)),
          ),
          const FieldLabel('Motion'),
          Row(
            children: [
              for (final m in MotionLevel.values) ...[
                Expanded(
                  child: PillChip(
                    label: m.label,
                    selected: look.motion == m,
                    onTap: () => save(look.copyWith(motion: m)),
                  ),
                ),
                if (m != MotionLevel.off) const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Calm keeps transitions but makes them quicker and stops lists sliding in one by one. '
            'If your phone is set to remove animations, Hisaab follows it.',
            style: ts(12, 600, p.textFaint, height: 1.4),
          ),
        ],
      ),
    );
  }
}

/// A small card that shows the chosen colours on real-looking numbers.
class _Preview extends StatelessWidget {
  const _Preview();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return AnimatedContainer(
      duration: context.motion(320),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.alphaBlend(p.accent.withValues(alpha: .10), p.surface2), p.surface],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: p.accent.withValues(alpha: .25)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 64,
            height: 64,
            child: TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: p.accent),
              duration: context.motion(320),
              builder: (_, c, _) => CircularProgressIndicator(
                value: .62,
                strokeWidth: 7,
                strokeCap: StrokeCap.round,
                color: c,
                backgroundColor: p.surface2,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Left to spend', style: ts(12.5, 650, p.textDim)),
                Text('₹12,400', style: ts(24, 800, p.text, tabular: true)),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text('+₹25,072', style: ts(12.5, 750, p.mint, tabular: true)),
                    const SizedBox(width: 10),
                    Text('−₹8,350', style: ts(12.5, 750, p.coral, tabular: true)),
                  ],
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(12)),
            child: Text('Save', style: ts(13, 750, p.onAccent)),
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.label, required this.color, required this.selected, required this.onTap});
  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: context.motion(220),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: .12) : p.surface2,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: selected ? color : Colors.transparent, width: 1.4),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: context.motion(220),
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [color, Color.lerp(color, Colors.white, .35)!]),
                boxShadow: selected ? [BoxShadow(color: color.withValues(alpha: .45), blurRadius: 14)] : null,
              ),
              child: selected ? const Icon(Icons.check_rounded, size: 18, color: Color(0xFF0B0D11)) : null,
            ),
            const SizedBox(height: 6),
            Text(label, style: ts(12.5, 700, selected ? p.text : p.textDim)),
          ],
        ),
      ),
    );
  }
}

/// A tiny drawing of the screen in that background: page, a card and an accent dot.
class _BackdropTile extends StatelessWidget {
  const _BackdropTile({required this.backdrop, required this.palette, required this.selected, required this.onTap});
  final Backdrop backdrop;
  final Palette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final q = palette;
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: context.motion(220),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: q.bg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: selected ? p.accent : p.line, width: selected ? 1.6 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(color: q.surface, borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(color: q.accent, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Container(
                        height: 6,
                        decoration: BoxDecoration(color: q.surface2, borderRadius: BorderRadius.circular(3)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(child: Text(backdrop.label, style: ts(12.5, 700, q.text))),
                if (selected) Icon(Icons.check_circle_rounded, size: 16, color: p.accent),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
