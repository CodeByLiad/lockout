import 'package:flutter/material.dart';

import '../../theme/lockout_colors.dart';

/// One bar in [PvCapsuleBars].
class PvBar {
  const PvBar({
    required this.label,
    required this.fraction,
    this.highlight = false,
    this.faded = false,
    this.tooltip,
    this.showDot = false,
  });

  final String label;

  /// 0..1 of the track that is filled, from the bottom.
  final double fraction;

  /// Today: filled in the warm colour, label in the warm colour.
  final bool highlight;

  /// Draws a light dot near the top of the fill (Progress.dc.html's
  /// highlighted bar). Main.dc.html's week bars have none.
  final bool showDot;

  /// Planned but not done yet: the fill is drawn at 30% opacity.
  final bool faded;
  final String? tooltip;
}

/// A row of rounded capsule bars with a one-letter label under each, read
/// by screen readers as one [semanticLabel].
class PvCapsuleBars extends StatelessWidget {
  const PvCapsuleBars({
    super.key,
    required this.bars,
    this.height = 56,
    this.barWidth = 22,
    required this.semanticLabel,
  });

  final List<PvBar> bars;
  final double height;
  final double barWidth;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final labelStyle = Theme.of(context)
        .textTheme
        .labelSmall
        ?.copyWith(color: c.muted, fontSize: 10, fontWeight: FontWeight.w700);
    return Semantics(
      label: semanticLabel,
      container: true,
      child: ExcludeSemantics(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final bar in bars)
              // Each bar takes an equal share so large text or many buckets
              // shrink the capsule and label instead of overflowing the row.
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _Capsule(
                        bar: bar,
                        width: barWidth < box.maxWidth - 2
                            ? barWidth
                            : (box.maxWidth - 2).clamp(4.0, barWidth),
                        height: height,
                        colors: c,
                      ),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          bar.label,
                          style: bar.highlight
                              ? labelStyle?.copyWith(color: c.warm)
                              : labelStyle,
                          maxLines: 1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Capsule extends StatelessWidget {
  const _Capsule({
    required this.bar,
    required this.width,
    required this.height,
    required this.colors,
  });

  final PvBar bar;
  final double width;
  final double height;
  final LockoutColors colors;

  @override
  Widget build(BuildContext context) {
    final fraction = bar.fraction.isNaN ? 0.0 : bar.fraction.clamp(0.0, 1.0);
    final fill = bar.highlight ? colors.warm : colors.primary;
    final radius = BorderRadius.circular(width / 2);
    Widget capsule = ClipRRect(
      borderRadius: radius,
      child: SizedBox(
        width: width,
        height: height,
        child: DecoratedBox(
          decoration: BoxDecoration(color: colors.track),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: FractionallySizedBox(
              heightFactor: fraction,
              widthFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: bar.faded ? fill.withValues(alpha: .3) : fill,
                  borderRadius: radius,
                ),
                child: bar.showDot && fraction > 0
                    ? Align(
                        alignment: Alignment.topCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Container(
                            width: width * .3,
                            height: width * .3,
                            decoration: BoxDecoration(
                              color: colors.card,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      )
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
    if (bar.tooltip != null) {
      capsule = Tooltip(message: bar.tooltip!, child: capsule);
    }
    return capsule;
  }
}
