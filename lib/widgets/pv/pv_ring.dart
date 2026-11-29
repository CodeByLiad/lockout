import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/lockout_colors.dart';

/// A circular progress ring with a round cap, drawn clockwise from the top,
/// with an optional [child] centred inside.
class PvRing extends StatelessWidget {
  const PvRing({
    super.key,
    required this.fraction,
    this.size = 96,
    this.stroke = 8,
    this.color,
    this.track,
    this.child,
  });

  final double fraction;
  final double size;
  final double stroke;
  final Color? color;
  final Color? track;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final value = fraction.isNaN ? 0.0 : fraction.clamp(0.0, 1.0);
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _RingPainter(
          fraction: value,
          stroke: stroke,
          color: color ?? c.primary,
          track: track ?? c.track,
        ),
        child: child == null ? null : Center(child: child),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.fraction,
    required this.stroke,
    required this.color,
    required this.track,
  });

  final double fraction;
  final double stroke;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawArc(rect, 0, math.pi * 2, false, base);
    if (fraction <= 0) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * fraction, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction ||
      old.stroke != stroke ||
      old.color != color ||
      old.track != track;
}
