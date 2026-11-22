// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../theme/palette.dart';
import '../../theme/theme.dart';

/// The Hisaab mark: an "=" whose lower bar flicks up into a tick - "hisaab barabar" (settled).
/// [settle] 0 = plain "=", 1 = finished mark. Same geometry as the launcher icon.
class HisaabMarkPainter extends CustomPainter {
  HisaabMarkPainter({required this.color, this.settle = 1, this.stroke = 8});
  final Color color;
  final double settle;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    // Design box is 50 x 28 units.
    final s = size.width / 50;
    canvas.save();
    canvas.translate(0, (size.height - 28 * s) / 2);
    canvas.scale(s);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawLine(const Offset(4, 6), const Offset(26, 6), paint);
    final t = Curves.easeOutBack.transform(settle.clamp(0, 1)).clamp(0.0, 1.08);
    final corner = Offset(lerpDouble(26, 28, t)!, 24);
    final end = Offset(lerpDouble(26, 46, t)!, lerpDouble(24, 4, t)!);
    final path = Path()
      ..moveTo(4, 24)
      ..lineTo(corner.dx, corner.dy)
      ..lineTo(end.dx, end.dy);
    canvas.drawPath(path, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(HisaabMarkPainter old) => old.settle != settle || old.color != color;
}

/// App-icon style tile with the mark. Plays the "= becomes tick" animation once when [animate].
class HisaabLogo extends StatefulWidget {
  const HisaabLogo({super.key, this.size = 56, this.animate = false, this.tile = true});
  final double size;
  final bool animate;
  final bool tile;

  @override
  State<HisaabLogo> createState() => _HisaabLogoState();
}

class _HisaabLogoState extends State<HisaabLogo> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.animate || context.motion(1) == Duration.zero) {
      _c.value = 1;
    } else if (_c.status == AnimationStatus.dismissed) {
      Future.delayed(const Duration(milliseconds: 250), () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final mark = AnimatedBuilder(
      animation: _c,
      builder: (_, _) => CustomPaint(
        size: Size(widget.size * (widget.tile ? .5 : 1), widget.size * (widget.tile ? .3 : .56)),
        painter: HisaabMarkPainter(color: widget.tile ? p.mint : p.mint, settle: _c.value),
      ),
    );
    if (!widget.tile) return mark;
    return Container(
      width: widget.size,
      height: widget.size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.size * .3),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1A1F27), Color(0xFF0B0D11)],
        ),
        border: Border.all(color: p.mint.withValues(alpha: .18)),
        boxShadow: [BoxShadow(color: p.mint.withValues(alpha: .18), blurRadius: widget.size * .4, spreadRadius: -6)],
      ),
      child: mark,
    );
  }
}

/// Geometric wolf head (same path as every BlackWolf app), eye notches cut out.
class WolfMarkPainter extends CustomPainter {
  WolfMarkPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 12;
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..moveTo(0, 0)
      ..lineTo(4.2, 3.6)
      ..lineTo(7.8, 3.6)
      ..lineTo(12, 0)
      ..lineTo(11.2, 7.2)
      ..lineTo(6, 12)
      ..lineTo(0.8, 7.2)
      ..close()
      ..moveTo(3.2, 5.6)
      ..lineTo(5.2, 6.6)
      ..lineTo(3.6, 7.2)
      ..close()
      ..moveTo(8.8, 5.6)
      ..lineTo(6.8, 6.6)
      ..lineTo(8.4, 7.2)
      ..close();
    canvas.scale(s);
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(WolfMarkPainter old) => old.color != color;
}

/// BlackWolf signature: wolf mark + tracked wordmark between thin lines. Quiet until pressed.
class BlackWolfSignature extends StatefulWidget {
  const BlackWolfSignature({super.key});

  @override
  State<BlackWolfSignature> createState() => _BlackWolfSignatureState();
}

class _BlackWolfSignatureState extends State<BlackWolfSignature> {
  bool _lit = false;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget line() => Container(width: 34, height: 1, color: p.textFaint.withValues(alpha: .6));
    return Tooltip(
      message: 'BlackWolf™',
      child: GestureDetector(
        onTapDown: (_) => setState(() => _lit = true),
        onTapUp: (_) => setState(() => _lit = false),
        onTapCancel: () => setState(() => _lit = false),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: _lit ? 1 : .55,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              line(),
              const SizedBox(width: 10),
              CustomPaint(size: const Size(12, 12), painter: WolfMarkPainter(p.mint)),
              const SizedBox(width: 8),
              Text('BlackWolf', style: ts(11, 600, p.textDim, spacing: 1.6)),
              const SizedBox(width: 10),
              line(),
            ],
          ),
        ),
      ),
    );
  }
}
