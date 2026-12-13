// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../data/money.dart';
import '../../theme/look.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import 'effects.dart';

/// Shrinks a little under the finger and springs back. Wrap any tappable thing.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.onLongPress, this.scale = .96, this.haptic = true});
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final bool haptic;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> with SingleTickerProviderStateMixin {
  // Real spring physics: press sinks quickly, release springs back with a small bounce,
  // and a quick tap keeps its speed instead of restarting.
  static const _down = SpringDescription(mass: 1, stiffness: 900, damping: 48);
  static const _up = SpringDescription(mass: 1, stiffness: 380, damping: 15);
  late final AnimationController _c = AnimationController.unbounded(vsync: this, value: 1);

  void _to(double target, SpringDescription spring) {
    if (context.motion(1) == Duration.zero) {
      _c.value = 1;
      return;
    }
    _c.animateWith(SpringSimulation(spring, _c.value, target, _c.velocity));
  }

  void _set(bool down) => down ? _to(widget.scale, _down) : _to(1, _up);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapUp: enabled ? (_) => _set(false) : null,
      onTapCancel: () => _set(false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic) Haptics.selectionClick();
              widget.onTap!();
            },
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              _set(false);
              Haptics.mediumImpact();
              widget.onLongPress!();
            },
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Transform.scale(scale: _c.value, child: child),
        child: widget.child,
      ),
    );
  }
}

/// A spring as a curve: settles with a small natural overshoot instead of a hard stop.
/// [damping] 1 = no overshoot, lower = bouncier. Ends exactly at 1.
class SpringCurve extends Curve {
  const SpringCurve({this.damping = .72, this.stiffness = 10});
  final double damping, stiffness;

  @override
  double transformInternal(double t) {
    final w = stiffness, z = damping;
    final wd = w * math.sqrt(1 - z * z);
    return 1 - math.exp(-z * w * t) * (math.cos(wd * t) + (z * w / wd) * math.sin(wd * t));
  }
}

/// The app's two springs: a gentle one for moving things, a livelier one for things that pop in.
const kSpring = SpringCurve();
const kSpringPop = SpringCurve(damping: .58, stiffness: 11);

/// Fades, slides up and grows a touch into place once, after [index] x 45 ms, settling on a spring.
/// Used for staggered lists and screens.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({super.key, required this.child, this.index = 0, this.dy = 14});
  final Widget child;
  final int index;
  final double dy;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 620));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // Animate only the first screenful. Rows that appear because you scrolled show at once,
    // otherwise a fast fling shows blank rows that fade in late.
    final pos = Scrollable.maybeOf(context)?.position;
    final scrolled = pos != null && pos.hasPixels && pos.pixels > 0;
    if (context.motion(1) == Duration.zero || scrolled) {
      _c.value = 1;
      return;
    }
    // Calm motion: everything appears together instead of one by one.
    final calm = context.pal.look.motion == MotionLevel.calm;
    final delay = calm ? Duration.zero : Duration(milliseconds: 45 * widget.index.clamp(0, 10));
    Future.delayed(delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fade = CurvedAnimation(parent: _c, curve: const Interval(0, .5, curve: Curves.easeOut));
    final move = CurvedAnimation(parent: _c, curve: kSpring);
    return FadeTransition(
      opacity: fade,
      child: AnimatedBuilder(
        animation: move,
        child: widget.child,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, widget.dy * 1.4 * (1 - move.value)),
          child: Transform.scale(scale: .97 + .03 * move.value, child: child),
        ),
      ),
    );
  }
}

/// Money that rolls like a meter: each digit spins on its own wheel from the old value to the new
/// one (from zero the first time). Digits that are not reached yet fade in as the number grows.
class CountUpMoney extends StatefulWidget {
  const CountUpMoney(this.paise, {super.key, required this.style, this.ms = 900});
  final int paise;
  final TextStyle style;
  final int ms;

  @override
  State<CountUpMoney> createState() => _CountUpMoneyState();
}

class _CountUpMoneyState extends State<CountUpMoney> {
  int _from = 0;

  @override
  void didUpdateWidget(CountUpMoney old) {
    super.didUpdateWidget(old);
    if (old.paise != widget.paise) _from = old.paise;
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final target = (widget.paise / 100).round();
    // Layout comes from the final text (₹, commas), so nothing jumps while it rolls.
    final text = rupees(target * 100);
    return TweenAnimationBuilder<double>(
      key: ValueKey(widget.paise),
      tween: Tween(begin: (_from / 100).roundToDouble(), end: target.toDouble()),
      duration: context.motion(widget.ms),
      curve: Curves.easeOutQuart,
      builder: (_, v, _) => _Meter(text: text, value: v.abs(), style: style),
    );
  }
}

class _Meter extends StatelessWidget {
  const _Meter({required this.text, required this.value, required this.style});
  final String text;
  final double value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final chars = text.characters.toList();
    // Place value of each digit, counted from the right (decimals never show here).
    final places = List<int>.filled(chars.length, -1);
    var k = 0;
    for (var i = chars.length - 1; i >= 0; i--) {
      if (RegExp(r'[0-9]').hasMatch(chars[i])) places[i] = k++;
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < chars.length; i++)
          places[i] < 0 ? Text(chars[i], style: style) : _Wheel(place: places[i], value: value, style: style),
      ],
    );
  }
}

/// One digit wheel. The ones wheel turns smoothly; higher wheels turn only while the one below
/// rolls over from 9 to 0, like a real meter.
class _Wheel extends StatelessWidget {
  const _Wheel({required this.place, required this.value, required this.style});
  final int place;
  final double value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final unit = math.pow(10, place).toDouble();
    final whole = (value / unit).floorToDouble();
    // This wheel moves only during the last step of the wheels below it (…99 -> …00),
    // so at any whole number every wheel sits exactly on a digit.
    final carry = place == 0 ? 0.0 : ((value % unit) - (unit - 1)).clamp(0.0, 1.0);
    final pos = place == 0 ? value % 10 : (whole % 10) + carry;
    final d0 = pos.floor() % 10;
    final f = pos - pos.floor();
    // Leading digits fade in as the number reaches them.
    final show = place == 0 ? 1.0 : (value / unit).clamp(0.0, 1.0);
    return Opacity(
      opacity: show,
      child: ClipRect(
        child: Stack(
          children: [
            Opacity(opacity: 0, child: Text('0', style: style)),
            Positioned.fill(
              child: FractionalTranslation(
                translation: Offset(0, -f),
                child: Text('$d0', style: style),
              ),
            ),
            if (f > 0.001)
              Positioned.fill(
                child: FractionalTranslation(
                  translation: Offset(0, 1 - f),
                  child: Text('${(d0 + 1) % 10}', style: style),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A thin progress bar that fills on a spring the first time and glides when its value changes.
class SoftBar extends StatelessWidget {
  const SoftBar({super.key, required this.value, required this.color, this.track, this.height = 6});
  final double value;
  final Color color;
  final Color? track;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
      duration: context.motion(900),
      curve: kSpring,
      builder: (_, v, _) => Container(
        height: height,
        decoration: BoxDecoration(color: track ?? p.surface2, borderRadius: BorderRadius.circular(height)),
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: v.clamp(0.0, 1.0),
          child: Container(
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(height)),
          ),
        ),
      ),
    );
  }
}

class RingSegment {
  const RingSegment(this.value, this.color);
  final double value;
  final Color color;
}

/// Donut with rounded, gapped segments. Sweeps in once when first shown.
class MoneyRing extends StatefulWidget {
  const MoneyRing({
    super.key,
    required this.segments,
    required this.track,
    this.size = 168,
    this.width = 14,
    this.child,
  });
  final List<RingSegment> segments;
  final Color track;
  final double size;
  final double width;
  final Widget? child;

  @override
  State<MoneyRing> createState() => _MoneyRingState();
}

class _MoneyRingState extends State<MoneyRing> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.status == AnimationStatus.dismissed) {
      if (context.motion(1) == Duration.zero) {
        _c.value = 1;
      } else {
        _c.forward();
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, child) => CustomPaint(
          painter: _RingPainter(widget.segments, widget.track, widget.width, Curves.easeOutExpo.transform(_c.value)),
          child: child,
        ),
        child: Center(child: widget.child),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.segments, this.track, this.width, this.progress);
  final List<RingSegment> segments;
  final Color track;
  final double width;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = rect.deflate(width / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, math.pi * 2, false, base..color = track);
    final total = segments.fold<double>(0, (a, s) => a + math.max(0, s.value));
    if (total <= 0) return;
    final visible = segments.where((s) => s.value > 0).toList();
    final gap = visible.length > 1 ? (width * 1.15) / (size.width / 2) : 0.0;
    var start = -math.pi / 2;
    final sweepAll = math.pi * 2 * progress;
    var drawn = 0.0;
    for (final s in visible) {
      var sweep = math.pi * 2 * (s.value / total);
      if (drawn + sweep > sweepAll) sweep = math.max(0, sweepAll - drawn);
      final draw = math.max(0.0, sweep - gap);
      if (draw > 0.001) {
        canvas.drawArc(r, start + gap / 2, draw, false, base..color = s.color);
      }
      start += math.pi * 2 * (s.value / total);
      drawn += math.pi * 2 * (s.value / total);
      if (drawn >= sweepAll) break;
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.progress != progress || o.segments != segments || o.track != track;
}

/// Rounded card surface used across screens. No border: it stands out by being a shade lighter.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.color, this.gradient});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? p.surface) : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(24),
      ),
      child: child,
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.action, this.onAction});
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
      child: Row(
        children: [
          Expanded(child: Text(text, style: ts(15, 700, p.text))),
          if (action != null)
            Pressable(
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(action!, style: ts(13, 700, p.accent)),
                    Icon(Icons.chevron_right_rounded, size: 18, color: p.accent),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Small rounded chip; [selected] fills it with the accent.
class PillChip extends StatelessWidget {
  const PillChip({
    super.key,
    required this.label,
    this.icon,
    this.selected = false,
    this.onTap,
    this.color,
    this.dense = false,
    this.dropdown = false,
  });
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;
  final Color? color;
  final bool dense;

  /// Shows a small down-arrow so the chip reads as "tap to choose".
  final bool dropdown;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final accent = color == null ? p.accent : p.soft(color!);
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: context.motion(220),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.symmetric(horizontal: dense ? 11 : 14, vertical: dense ? 7 : 10),
        decoration: BoxDecoration(
          color: selected ? (color == null ? p.accentSoft : accent.withValues(alpha: .16)) : p.surface2,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? accent.withValues(alpha: .45) : Colors.transparent, width: 1.2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: dense ? 15 : 17, color: selected ? accent : p.textDim),
              SizedBox(width: dense ? 5 : 7),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ts(dense ? 12.5 : 13.5, 650, selected ? accent : p.text),
              ),
            ),
            if (dropdown) ...[
              const SizedBox(width: 2),
              Icon(Icons.expand_more_rounded, size: dense ? 16 : 18, color: selected ? accent : p.textDim),
            ],
          ],
        ),
      ),
    );
  }
}

/// Rounded square with an icon, used for categories. Calm: a plain surface with the icon in a
/// softened version of the category colour, so a list of many categories stays quiet.
class IconBubble extends StatelessWidget {
  const IconBubble({super.key, required this.icon, required this.color, this.size = 42});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: context.pal.surface2, borderRadius: BorderRadius.circular(size * .34)),
      child: Icon(icon, color: context.pal.soft(color), size: size * .48),
    );
  }
}

/// Big filled action button.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, this.onTap, this.icon, this.color});
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final enabled = onTap != null;
    final c = color ?? p.accent;
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: context.motion(220),
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: enabled ? c : p.surface2,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, color: enabled ? p.onAccent : p.textFaint, size: 20),
              const SizedBox(width: 8),
            ],
            Text(label, style: ts(16, 750, enabled ? p.onAccent : p.textFaint)),
          ],
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.body});
  final Widget icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: ts(17, 700, p.text)),
          const SizedBox(height: 6),
          Text(body, textAlign: TextAlign.center, style: ts(14, 500, p.textDim, height: 1.45)),
        ],
      ),
    );
  }
}

void toast(BuildContext context, String msg, {String? action, VoidCallback? onAction}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(
    SnackBar(
      content: Text(msg),
      duration: const Duration(seconds: 4),
      action: action == null ? null : SnackBarAction(label: action, onPressed: onAction ?? () {}),
    ),
  );
}

/// Sliding segmented switch. The thumb settles on a firm spring and is clipped to the track,
/// so it can never spill outside the box. Optional per-segment accent colours.
class SegmentSwitch extends StatelessWidget {
  const SegmentSwitch({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.colors,
    this.height = 46,
    this.solidThumb = false,
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final List<Color>? colors;
  final double height;

  /// Plain surface-coloured thumb (tabs) instead of a tinted, outlined one (modes).
  final bool solidThumb;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = colors?[index] ?? p.accent;
    return Container(
      height: height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(16)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth / labels.length;
            return Stack(
              children: [
                AnimatedPositioned(
                  duration: context.motion(520),
                  curve: const SpringCurve(damping: .8, stiffness: 11),
                  left: w * index,
                  top: 0,
                  bottom: 0,
                  width: w,
                  child: AnimatedContainer(
                    duration: context.motion(340),
                    decoration: BoxDecoration(
                      color: solidThumb ? p.surface : c.withValues(alpha: .16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (var i = 0; i < labels.length; i++)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            if (i == index) return;
                            Haptics.selectionClick();
                            onChanged(i);
                          },
                          child: Center(
                            child: FittedBox(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                child: AnimatedDefaultTextStyle(
                                  duration: context.motion(200),
                                  style: ts(
                                    14,
                                    700,
                                    i == index ? (solidThumb ? p.text : (colors?[i] ?? p.accent)) : p.textDim,
                                  ),
                                  child: Text(labels[i]),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
