import 'package:flutter/material.dart';

import '../../theme/lockout_colors.dart';
import 'pv_buttons.dart';

/// Minus / value / plus stepper clamped to [min]..[max].
class PvStepper extends StatelessWidget {
  const PvStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.max = 20,
    required this.semanticNoun,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;

  /// Plural noun for the button labels: "Fewer sets" / "More sets".
  final String semanticNoun;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PvIconCircle(
          icon: Icons.remove_rounded,
          semanticLabel: 'Fewer $semanticNoun',
          size: 36,
          background: c.track,
          onPressed: value > min ? () => onChanged(value - 1) : null,
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 28),
          child: Semantics(
            liveRegion: true,
            label: '$value $semanticNoun',
            excludeSemantics: true,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: text.titleMedium!.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
        PvIconCircle(
          icon: Icons.add_rounded,
          semanticLabel: 'More $semanticNoun',
          size: 36,
          background: c.track,
          onPressed: value < max ? () => onChanged(value + 1) : null,
        ),
      ],
    );
  }
}
