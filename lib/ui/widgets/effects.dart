// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/look.dart';
import '../../theme/palette.dart';

/// Haptics that follow Settings > Appearance > Haptics. Use these instead of [HapticFeedback].
abstract final class Haptics {
  /// Set from the app's look whenever it changes (see app.dart).
  static bool enabled = true;

  static Future<void> selectionClick() async {
    if (enabled) await HapticFeedback.selectionClick();
  }

  static Future<void> lightImpact() async {
    if (enabled) await HapticFeedback.lightImpact();
  }

  static Future<void> mediumImpact() async {
    if (enabled) await HapticFeedback.mediumImpact();
  }

  static Future<void> heavyImpact() async {
    if (enabled) await HapticFeedback.heavyImpact();
  }
}

/// The soft colour wash behind the main screens. Drawn once when still; with "Moving aurora"
/// it drifts on a slow loop that stops whenever the screen is hidden or the app is in the background.
class AmbientBackground extends StatefulWidget {
  const AmbientBackground({super.key, required this.child});
  final Widget child;

  @override
  State<AmbientBackground> createState() => _AmbientBackgroundState();
}

class _AmbientBackgroundState extends State<AmbientBackground>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  /// One full drift takes this long, so the movement is barely noticeable.
  static const _cycle = Duration(seconds: 28);
  late final AnimationController _c = AnimationController(vsync: this, duration: _cycle);
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  bool get _moving {
    if (!mounted || !_foreground) return false;
    final look = context.pal.look;
    return look.glow && look.aurora && context.motion(1) != Duration.zero;
  }

  void _sync() {
    if (_moving) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (!p.look.glow) return widget.child;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _GlowPainter(
                accent: p.accent,
                second: p.look.theme == ColorTheme.ocean ? p.violet : p.sky,
                strength: dark ? 1 : .6,
                t: _c,
              ),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _GlowPainter extends CustomPainter {
  _GlowPainter({required this.accent, required this.second, required this.strength, required this.t})
    : super(repaint: t);
  final Color accent, second;
  final double strength;
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    final a = t.value * 2 * math.pi;
    void blob(Offset c, double r, Color color, double alpha) {
      final rect = Rect.fromCircle(center: c, radius: r);
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: alpha * strength),
              color.withValues(alpha: 0),
            ],
          ).createShader(rect),
      );
    }

    final w = size.width, h = size.height;
    blob(Offset(w * (.15 + .08 * math.sin(a)), h * (.08 + .04 * math.cos(a))), w * .9, accent, .16);
    blob(Offset(w * (.95 - .08 * math.cos(a)), h * (.55 + .05 * math.sin(a))), w * .8, second, .07);
  }

  @override
  bool shouldRepaint(_GlowPainter old) =>
      old.accent != accent || old.second != second || old.strength != strength || old.t != t;
}

/// A short confetti burst over everything, then gone. Does nothing when Celebrations or motion are off.
void celebrate(BuildContext context) {
  final p = context.pal;
  if (!p.look.celebrate || context.motion(1) == Duration.zero) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  Haptics.mediumImpact();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => IgnorePointer(
      child: _Burst(colors: [p.accent, p.mint, p.amber, p.sky, p.violet, p.coral], onDone: () => entry.remove()),
    ),
  );
  overlay.insert(entry);
}

class _Burst extends StatefulWidget {
  const _Burst({required this.colors, required this.onDone});
  final List<Color> colors;
  final VoidCallback onDone;

  @override
  State<_Burst> createState() => _BurstState();
}

class _BurstState extends State<_Burst> with SingleTickerProviderStateMixin {
  static const _pieces = 46;
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))
    ..forward().whenComplete(widget.onDone);
  final _rnd = math.Random();
  late final List<_Piece> _list = [
    for (var i = 0; i < _pieces; i++)
      _Piece(
        angle: -math.pi / 2 + (_rnd.nextDouble() - .5) * math.pi * .9,
        speed: .55 + _rnd.nextDouble() * .55,
        spin: (_rnd.nextDouble() - .5) * 10,
        size: 5 + _rnd.nextDouble() * 5,
        color: widget.colors[i % widget.colors.length],
      ),
  ];

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(size: Size.infinite, painter: _BurstPainter(_list, _c)),
  );
}

class _Piece {
  const _Piece({required this.angle, required this.speed, required this.spin, required this.size, required this.color});
  final double angle, speed, spin, size;
  final Color color;
}

class _BurstPainter extends CustomPainter {
  _BurstPainter(this.pieces, this.t) : super(repaint: t);
  final List<_Piece> pieces;
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    final v = Curves.easeOutCubic.transform(t.value);
    final origin = Offset(size.width / 2, size.height * .62);
    final reach = size.height * .55;
    final fade = (1 - t.value).clamp(0.0, 1.0);
    for (final p in pieces) {
      final d = reach * p.speed * v;
      final pos =
          origin +
          Offset(math.cos(p.angle) * d, math.sin(p.angle) * d) +
          Offset(0, size.height * .35 * t.value * t.value); // gravity
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(p.spin * t.value);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * .55),
          const Radius.circular(1.5),
        ),
        Paint()..color = p.color.withValues(alpha: fade),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => false;
}
