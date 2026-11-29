import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/exercise_media.dart';
import '../../data/muscle_polygons.dart';
import '../../theme/lockout_colors.dart';

enum MuscleView { front, back }

/// Line-art body map with the worked muscles filled in.
///
/// Polygons come from react-body-highlighter (MIT). Primary regions are
/// filled warm, secondary regions a paler warm, every other region a pale
/// neutral so the body outline stays readable.
class PvMuscleMap extends StatelessWidget {
  const PvMuscleMap({
    super.key,
    required this.primary,
    this.secondary = const {},
    this.view = MuscleView.front,
    this.width = 76,
    required this.semanticLabel,
    this.colors,
  });

  final Set<MuscleRegion> primary;
  final Set<MuscleRegion> secondary;
  final MuscleView view;
  final double width;
  final String semanticLabel;

  /// Overrides the theme tokens, e.g. light tokens on a light cover tile.
  final LockoutColors? colors;

  @override
  Widget build(BuildContext context) {
    final c = colors ?? LockoutColors.of(context);
    final box = MusclePolygons.viewBox;
    final height = width * box.height / box.width;
    return Semantics(
      image: true,
      label: semanticLabel,
      child: SizedBox(
        width: width,
        height: height,
        child: CustomPaint(
          painter: _MuscleMapPainter(
            primary: primary,
            secondary: secondary,
            view: view,
            base: Color.lerp(c.card, c.primarySoft, .5)!,
            baseStroke: c.muted,
            hot: c.warm,
            hotStroke: Color.lerp(c.warm, c.ink, .35)!,
            mild: Color.lerp(c.warm, c.card, .55)!,
          ),
        ),
      ),
    );
  }
}

class _MuscleMapPainter extends CustomPainter {
  _MuscleMapPainter({
    required this.primary,
    required this.secondary,
    required this.view,
    required this.base,
    required this.baseStroke,
    required this.hot,
    required this.hotStroke,
    required this.mild,
  });

  final Set<MuscleRegion> primary;
  final Set<MuscleRegion> secondary;
  final MuscleView view;
  final Color base, baseStroke, hot, hotStroke, mild;

  @override
  void paint(Canvas canvas, Size size) {
    final box = MusclePolygons.viewBox;
    final scale = math.min(size.width / box.width, size.height / box.height);
    final dx = (size.width - box.width * scale) / 2;
    final dy = (size.height - box.height * scale) / 2;
    final strokeWidth = math.max(1.0, 7 * scale);

    final fill = Paint()..style = PaintingStyle.fill;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeJoin = StrokeJoin.round;

    Path toPath(List<double> pts) {
      final path = Path()
        ..moveTo(dx + pts[0] * scale, dy + pts[1] * scale);
      for (var i = 2; i + 1 < pts.length; i += 2) {
        path.lineTo(dx + pts[i] * scale, dy + pts[i + 1] * scale);
      }
      return path..close();
    }

    void draw(List<double> pts, Color f, Color s) {
      if (pts.length < 6) return;
      final path = toPath(pts);
      canvas.drawPath(path, fill..color = f);
      canvas.drawPath(path, stroke..color = s);
    }

    final front = view == MuscleView.front;
    final regions = front ? MusclePolygons.front : MusclePolygons.back;
    final head = front ? MusclePolygons.frontHead : MusclePolygons.backHead;

    for (final p in head) {
      draw(p, base, baseStroke);
    }
    for (final entry in regions.entries) {
      final (Color f, Color s) = primary.contains(entry.key)
          ? (hot, hotStroke)
          : secondary.contains(entry.key)
              ? (mild, hotStroke)
              : (base, baseStroke);
      for (final p in entry.value) {
        draw(p, f, s);
      }
    }
  }

  @override
  bool shouldRepaint(_MuscleMapPainter old) =>
      old.view != view ||
      old.base != base ||
      old.hot != hot ||
      old.mild != mild ||
      old.baseStroke != baseStroke ||
      !_sameSet(old.primary, primary) ||
      !_sameSet(old.secondary, secondary);

  static bool _sameSet(Set<MuscleRegion> a, Set<MuscleRegion> b) =>
      a.length == b.length && a.containsAll(b);
}
