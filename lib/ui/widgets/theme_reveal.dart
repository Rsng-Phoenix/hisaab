// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../theme/palette.dart';

/// Changing theme, light/dark or Pure black: the new look grows out as a circle from your finger
/// over a still picture of the old one. Motion Off (or no picture) just switches.
/// Sits in MaterialApp.builder, so pages and open sheets change together.
class ThemeReveal extends StatefulWidget {
  const ThemeReveal({super.key, required this.child});
  final Widget child;

  /// True while a reveal runs: the app then switches theme at once (the circle is the animation).
  static bool running = false;

  /// Runs [change] behind the reveal. Safe to call from anywhere under the app.
  static Future<void> run(BuildContext context, Future<void> Function() change) {
    final s = context.findAncestorStateOfType<_ThemeRevealState>();
    return s == null ? change() : s._run(change);
  }

  @override
  State<ThemeReveal> createState() => _ThemeRevealState();
}

class _ThemeRevealState extends State<ThemeReveal> with SingleTickerProviderStateMixin {
  final _key = GlobalKey();
  late final AnimationController _c;
  ui.Image? _old;
  Offset _from = Offset.zero;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 720));
  }

  @override
  void dispose() {
    _c.dispose();
    _old?.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() change) async {
    final boundary = _key.currentContext?.findRenderObject();
    if (_busy || context.motion(1) == Duration.zero || boundary is! RenderRepaintBoundary) {
      await change();
      return;
    }
    _busy = true;
    var changed = false;
    try {
      final img = await boundary.toImage(pixelRatio: MediaQuery.devicePixelRatioOf(context));
      if (!mounted) {
        img.dispose();
        await change();
        return;
      }
      setState(() => _old = img);
      _c.value = 0;
      ThemeReveal.running = true;
      changed = true;
      await change();
      // One frame so the new theme is drawn under the picture before the circle opens.
      await WidgetsBinding.instance.endOfFrame;
      await _c.animateTo(1, curve: const Cubic(.2, .7, .1, 1));
    } catch (_) {
      if (!changed) await change();
    } finally {
      ThemeReveal.running = false;
      final old = _old;
      if (mounted) setState(() => _old = null);
      old?.dispose();
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final old = _old;
    return Listener(
      // Remember where the finger was: the circle starts there.
      onPointerDown: (e) => _from = e.position,
      behavior: HitTestBehavior.translucent,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(key: _key, child: widget.child),
          if (old != null)
            IgnorePointer(
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, _) {
                  final size = MediaQuery.sizeOf(context);
                  final far = [
                    Offset.zero,
                    Offset(size.width, 0),
                    Offset(0, size.height),
                    Offset(size.width, size.height),
                  ].map((c) => (c - _from).distance).reduce(math.max);
                  return ClipPath(
                    clipper: _Hole(_from, far * _c.value),
                    child: RawImage(image: old, fit: BoxFit.fill, width: size.width, height: size.height),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// Everything except a growing circle: the old look stays outside it.
class _Hole extends CustomClipper<Path> {
  const _Hole(this.center, this.radius);
  final Offset center;
  final double radius;

  @override
  Path getClip(Size size) => Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(Offset.zero & size)
    ..addOval(Rect.fromCircle(center: center, radius: radius));

  @override
  bool shouldReclip(_Hole old) => old.radius != radius || old.center != center;
}
