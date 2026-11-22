// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:math' as math;

import 'package:flutter/material.dart';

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

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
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
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: Duration(milliseconds: _down ? 90 : 260),
        curve: _down ? Curves.easeOut : Curves.elasticOut,
        child: widget.child,
      ),
    );
  }
}

/// Fades + slides its child in once, after [index] x 45 ms. Used for staggered lists.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({super.key, required this.child, this.index = 0, this.dy = 14});
  final Widget child;
  final int index;
  final double dy;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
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
    final a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: a,
      child: AnimatedBuilder(
        animation: a,
        child: widget.child,
        builder: (_, child) => Transform.translate(offset: Offset(0, widget.dy * (1 - a.value)), child: child),
      ),
    );
  }
}

/// Money text that rolls from its old value to the new one.
class CountUpMoney extends StatefulWidget {
  const CountUpMoney(this.paise, {super.key, required this.style, this.ms = 700});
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
    return TweenAnimationBuilder<double>(
      key: ValueKey(widget.paise),
      tween: Tween(begin: _from.toDouble(), end: widget.paise.toDouble()),
      duration: context.motion(widget.ms),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => Text(
        rupees(((v / 100).round()) * 100),
        style: widget.style,
        maxLines: 1,
        overflow: TextOverflow.fade,
        softWrap: false,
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
          painter: _RingPainter(widget.segments, widget.track, widget.width, Curves.easeOutQuart.transform(_c.value)),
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

/// Rounded card surface used across screens.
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
        border: Border.all(color: p.line.withValues(alpha: .7)),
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
    final accent = color ?? p.accent;
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: context.motion(220),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.symmetric(horizontal: dense ? 11 : 14, vertical: dense ? 7 : 10),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: .16) : p.surface2,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? accent.withValues(alpha: .7) : Colors.transparent, width: 1.2),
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

/// Coloured circle with an icon, used for categories.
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
      decoration: BoxDecoration(color: color.withValues(alpha: .16), borderRadius: BorderRadius.circular(size * .36)),
      child: Icon(icon, color: color, size: size * .5),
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
          boxShadow: enabled
              ? [BoxShadow(color: c.withValues(alpha: .35), blurRadius: 18, offset: const Offset(0, 6))]
              : null,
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

/// Sliding segmented switch. The thumb glides (no overshoot) and is clipped to the track,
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
                  duration: context.motion(340),
                  curve: Curves.easeOutQuart,
                  left: w * index,
                  top: 0,
                  bottom: 0,
                  width: w,
                  child: AnimatedContainer(
                    duration: context.motion(340),
                    decoration: BoxDecoration(
                      color: solidThumb ? p.surface : c.withValues(alpha: .18),
                      borderRadius: BorderRadius.circular(12),
                      border: solidThumb ? null : Border.all(color: c.withValues(alpha: .6)),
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
