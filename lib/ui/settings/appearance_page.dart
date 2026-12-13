// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../../theme/look.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/theme_reveal.dart';
import '../widgets/fields.dart';

/// Settings > Appearance: light/dark, colour theme, Pure black and effects.
class AppearancePage extends StatelessWidget {
  const AppearancePage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = context.pal;
    final look = s.look;
    final dark = Theme.of(context).brightness == Brightness.dark;
    Future<void> save(Look l) => s.saveLook(l);
    // Colour changes open as a circle from your finger; other switches just save.
    Future<void> reveal(Future<void> Function() change) => ThemeReveal.run(context, change);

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
                    onTap: () => reveal(() => s.saveProfile(s.profile.copyWith(themeMode: m.$1))),
                  ),
                ),
                if (m.$1 != 'light') const SizedBox(width: 8),
              ],
            ],
          ),
          const FieldLabel('Theme'),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.55,
            children: [
              for (final t in ColorTheme.values)
                _ThemeTile(
                  theme: t,
                  palette: Palette.build(Theme.of(context).brightness, look.copyWith(theme: t)),
                  selected: look.theme == t,
                  onTap: () => reveal(() => save(look.copyWith(theme: t))),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Money colours are the same in every theme: green is money in, red only when you go over.',
            style: ts(12, 600, p.textFaint, height: 1.4),
          ),
          const SizedBox(height: 12),
          SwitchRow(
            title: 'Pure black',
            sub: dark ? 'True black backgrounds. Saves battery on AMOLED screens' : 'Shows in dark mode',
            value: look.pureBlack,
            onChanged: (v) => reveal(() => save(look.copyWith(pureBlack: v))),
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
          const SizedBox(height: 12),
          _MoreEffects(
            children: [
              SwitchRow(
                title: 'Background glow',
                sub: 'A soft wash of the theme colour behind the main screens',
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
      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(24)),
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
                    Text('−₹8,350', style: ts(12.5, 750, p.text, tabular: true)),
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

/// One theme as a tiny screen in the current mode: page, a card with a number, the accent.
class _ThemeTile extends StatelessWidget {
  const _ThemeTile({required this.theme, required this.palette, required this.selected, required this.onTap});
  final ColorTheme theme;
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
        duration: context.motion(260),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: q.bg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? p.accent : p.line, width: selected ? 2 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(color: q.surface, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text('₹31,047', style: ts(15, 800, q.text, tabular: true)),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(color: q.accent, shape: BoxShape.circle),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(theme.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, 750, q.text)),
                      Text(theme.note, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(11, 600, q.textDim)),
                    ],
                  ),
                ),
                AnimatedScale(
                  scale: selected ? 1 : 0,
                  duration: context.motion(420),
                  curve: kSpringPop,
                  child: Icon(Icons.check_circle_rounded, size: 18, color: q.accent),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The extra effects, folded away so the page stays short. Opens with a tap.
class _MoreEffects extends StatefulWidget {
  const _MoreEffects({required this.children});
  final List<Widget> children;

  @override
  State<_MoreEffects> createState() => _MoreEffectsState();
}

class _MoreEffectsState extends State<_MoreEffects> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Pressable(
          scale: .98,
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Row(
              children: [
                Expanded(child: Text('More effects', style: ts(15, 700, p.text))),
                Text('Glow, glass, haptics', style: ts(12.5, 550, p.textDim)),
                const SizedBox(width: 6),
                AnimatedRotation(
                  turns: _open ? .5 : 0,
                  duration: context.motion(320),
                  curve: kSpring,
                  child: Icon(Icons.expand_more_rounded, color: p.textDim),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: context.motion(360),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _open
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.children)
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}
