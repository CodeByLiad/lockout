import 'package:flutter/material.dart';

import '../../theme/lockout_colors.dart';

/// Single-choice segmented control on a card surface.
class PvSegmented<T> extends StatelessWidget {
  const PvSegmented({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    required this.label,
  });

  /// Each option as `(value, label)`.
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;

  /// Group label for assistive tech.
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Semantics(
      label: label,
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(24),
          boxShadow: c.shadow,
        ),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Row(
            children: [
              for (final (value, optionLabel) in options)
                Expanded(
                  child: Semantics(
                    inMutuallyExclusiveGroup: true,
                    selected: value == selected,
                    button: true,
                    label: optionLabel,
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(value),
                      child: AnimatedContainer(
                        duration: reduced
                            ? Duration.zero
                            : const Duration(milliseconds: 200),
                        curve: Curves.easeOut,
                        constraints: const BoxConstraints(minHeight: 48),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: value == selected
                              ? c.ink
                              : c.card.withValues(alpha: 0),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          optionLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.labelLarge!.copyWith(
                            color: value == selected ? c.card : c.ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
