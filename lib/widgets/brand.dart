import 'dart:math' as math;
import 'dart:ui' show FontVariation;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The «ميقات» mark: the day's arc and the golden dot at the prayer time.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 120, this.tile = true});
  final double size;

  /// Draw the rounded gradient tile behind the mark.
  final bool tile;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _MarkPainter(tile)),
      );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.tile);
  final bool tile;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 200;
    Offset p(double x, double y) => Offset(x * u, y * u);
    if (tile) {
      final r = RRect.fromRectAndRadius(
          Offset.zero & size, Radius.circular(46 * u));
      canvas.drawRRect(
        r,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Brand.green, Brand.deep],
          ).createShader(Offset.zero & size),
      );
    }
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final oval = Rect.fromCircle(center: p(100, 146), radius: 64 * u);
    canvas.drawArc(oval, math.pi, math.pi,
        false, line..color = Brand.cream.withValues(alpha: .3)..strokeWidth = 9 * u);
    canvas.drawArc(oval, math.pi, math.pi * 0.635, false,
        line..color = Brand.cream..strokeWidth = 9 * u);
    final dot = p(100 + 64 * math.cos(math.pi * 1.635), 146 + 64 * math.sin(math.pi * 1.635));
    canvas.drawCircle(dot, 27 * u, Paint()..color = Brand.gold.withValues(alpha: .22));
    canvas.drawCircle(dot, 16 * u, Paint()..color = Brand.gold);
    canvas.drawLine(p(26, 146), p(174, 146),
        line..color = Brand.cream.withValues(alpha: .55)..strokeWidth = 6 * u);
  }

  @override
  bool shouldRepaint(covariant _MarkPainter old) => old.tile != tile;
}

/// The sun's path across the day; the dot sits at [progress] (0..1) between
/// the previous prayer and the next one.
class SunArc extends StatelessWidget {
  const SunArc({super.key, required this.progress, this.height = 74});
  final double progress;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _ArcPainter(progress.clamp(0.0, 1.0))),
      );
}

class _ArcPainter extends CustomPainter {
  _ArcPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final rx = size.width / 2 - 14;
    final ry = size.height - 16;
    final base = size.height - 4;
    final oval = Rect.fromCenter(center: Offset(cx, base), width: rx * 2, height: ry * 2);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 5;
    canvas.drawArc(oval, math.pi, math.pi, false,
        line..color = Brand.cream.withValues(alpha: .28));
    canvas.drawArc(oval, math.pi, math.pi * t, false, line..color = Brand.cream);
    final a = math.pi + math.pi * t;
    final dot = Offset(cx + rx * math.cos(a), base + ry * math.sin(a));
    canvas.drawCircle(dot, 15, Paint()..color = Brand.gold.withValues(alpha: .25));
    canvas.drawCircle(dot, 9, Paint()..color = Brand.gold);
  }

  @override
  bool shouldRepaint(covariant _ArcPainter old) => old.t != t;
}

/// «ميقات» in the brand display face.
TextStyle brandStyle(double size, Color color) => TextStyle(
      fontFamily: 'Reem',
      fontSize: size,
      color: color,
      fontVariations: const [FontVariation('wght', 700)],
      height: 1.2,
    );
