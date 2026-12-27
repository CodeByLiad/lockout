import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../theme/lockout_colors.dart';

/// Decorative blurred orange-to-lilac radial glow. Invisible to semantics
/// and to pointers.
///
/// Renders the artboards' blob 1:1: an elliptical [size] box (CSS
/// `border-radius:50%`) filled with `radial-gradient(circle at 50% 60%,
/// orange 0%, peach 32%, lilac/.75 62%, transparent 78%)` sized to the
/// farthest corner, then `filter: blur(8px)`. [size] is always honoured, even
/// when the parent is smaller, so the glow can bleed past a clipped card
/// edge; [alignment] and [offset] place it like CSS `right:-60px` etc.
class PvSunsetGlow extends StatelessWidget {
  const PvSunsetGlow({
    super.key,
    required this.size,
    this.alignment = Alignment.bottomLeft,
    this.offset = Offset.zero,
  });

  final Size size;
  final Alignment alignment;
  final Offset offset;

  static const _center = Alignment(0, .2);
  static const _paints = false;

  @override
  Widget build(BuildContext context) {
    // 60-30-10: no decorative glow. The widget stays so call sites keep their
    // layout; it paints nothing.
    if (!_paints) return const SizedBox.shrink();
    final c = LockoutColors.of(context);
    // CSS `circle` defaults to farthest-corner; Flutter radii are a fraction
    // of the shortest side.
    final dx = size.width / 2;
    final dy = size.height * .6;
    final radius = math.sqrt(dx * dx + dy * dy) / size.shortestSide;
    final blob = Transform.translate(
      offset: offset,
      child: ImageFiltered(
        imageFilter: ui.ImageFilter.blur(
          sigmaX: 8,
          sigmaY: 8,
          tileMode: TileMode.decal,
        ),
        child: SizedBox.fromSize(
          size: size,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              shape: const OvalBorder(),
              gradient: RadialGradient(
                center: _center,
                radius: radius,
                colors: [
                  c.glowStart,
                  c.glowMid,
                  c.glowEnd.withValues(alpha: .75),
                  c.glowEnd.withValues(alpha: 0),
                ],
                stops: const [0, .32, .62, .78],
              ),
            ),
          ),
        ),
      ),
    );
    return IgnorePointer(
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (!constraints.hasBoundedWidth || !constraints.hasBoundedHeight) {
              return blob;
            }
            return OverflowBox(
              alignment: alignment,
              minWidth: size.width,
              maxWidth: size.width,
              minHeight: size.height,
              maxHeight: size.height,
              child: blob,
            );
          },
        ),
      ),
    );
  }
}
