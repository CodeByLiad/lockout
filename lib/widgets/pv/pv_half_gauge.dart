import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/lockout_colors.dart';

/// Half-circle gauge: a sunset gradient arc on the track colour, with a
/// large value and a small label centred under the arc.
class PvHalfGauge extends StatelessWidget {
  const PvHalfGauge({
    super.key,
    required this.fraction,
    required this.centerValue,
    required this.centerLabel,
    this.width = 240,
    this.stroke = 18,
    this.semanticLabel,
  });

  /// 0..1, clamped.
  final double fraction;
  final String centerValue;
  final String centerLabel;
  final double width;
  final double stroke;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final f = fraction.isFinite ? fraction.clamp(0.0, 1.0) : 0.0;
    return Semantics(
      label: semanticLabel ?? '$centerValue $centerLabel',
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        height: width / 2 + stroke / 2,
        child: CustomPaint(
          painter: _HalfGaugePainter(
            fraction: f,
            stroke: stroke,
            track: c.track,
            colors: [c.glowStart, c.glowMid, c.glowEnd],
          ),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.only(bottom: stroke / 2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      centerValue,
                      style: text.headlineMedium?.copyWith(
                        color: c.ink,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    centerLabel,
                    style: text.bodyMedium?.copyWith(color: c.muted),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HalfGaugePainter extends CustomPainter {
  _HalfGaugePainter({
    required this.fraction,
    required this.stroke,
    required this.track,
    required this.colors,
  });

  final double fraction;
  final double stroke;
  final Color track;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = (size.width - stroke) / 2;
    final center = Offset(size.width / 2, stroke / 2 + radius);
    final rect = Rect.fromCircle(center: center, radius: radius);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi, false, base..color = track);
    if (fraction <= 0) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(colors: colors).createShader(rect);
    canvas.drawArc(rect, math.pi, math.pi * fraction, false, arc);
  }

  @override
  bool shouldRepaint(_HalfGaugePainter old) =>
      old.fraction != fraction ||
      old.stroke != stroke ||
      old.track != track ||
      old.colors != colors;
}
