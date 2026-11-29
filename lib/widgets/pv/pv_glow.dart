import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../theme/lockout_colors.dart';

/// Decorative blurred orange-to-lilac radial glow. Invisible to semantics
/// and to pointers.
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

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Align(
          alignment: alignment,
          child: Transform.translate(
            offset: offset,
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
              child: SizedBox.fromSize(
                size: size,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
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
          ),
        ),
      ),
    );
  }
}
