import 'package:flutter/material.dart';

import '../../theme/lockout_colors.dart';

/// Visual variants of [PvField].
enum PvFieldStyle {
  /// Label above a 54dp card field, radius 18 (the builder's `.fld`).
  regular,

  /// Label above a 58dp card field, radius 20, 18px bold value (the
  /// onboarding `.fld`).
  large,

  /// The onboarding `.tile`: one white radius-22 tile holding the label, a
  /// 24px w800 value and an optional [PvField.footer] (unit toggle or unit).
  tile,
}

/// Label-above filled text field: card fill, 1dp muted border, no shadow.
class PvField extends StatelessWidget {
  const PvField({
    super.key,
    required this.label,
    required this.controller,
    this.keyboardType,
    this.suffix,
    this.onChanged,
    this.textInputAction,
    this.focusNode,
    this.style = PvFieldStyle.regular,
    this.footer,
  });

  final String label;
  final TextEditingController controller;
  final TextInputType? keyboardType;

  /// Trailing unit text, e.g. "kg".
  final String? suffix;
  final ValueChanged<String>? onChanged;
  final TextInputAction? textInputAction;
  final FocusNode? focusNode;
  final PvFieldStyle style;

  /// Widget under the value in [PvFieldStyle.tile].
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final labelStyle = text.labelMedium?.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: c.muted,
    );
    if (style == PvFieldStyle.tile) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(22),
          boxShadow: c.shadow,
          // Input borders meet the 3:1 non-text contrast floor.
          border: Border.all(color: c.muted.withValues(alpha: .6)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(child: Text(label, style: labelStyle)),
              const SizedBox(height: 4),
              Semantics(
                label: label,
                textField: true,
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  keyboardType: keyboardType,
                  textInputAction: textInputAction,
                  onChanged: onChanged,
                  // Selection handles would sit over the footer toggle.
                  enableInteractiveSelection: false,
                  style: text.headlineSmall?.copyWith(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                    letterSpacing: 0,
                    color: c.ink,
                  ),
                  cursorColor: c.primary,
                  decoration: const InputDecoration(
                    isDense: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    // Hug the 24px value so the unit toggle below stays
                    // tappable.
                    constraints: BoxConstraints(minHeight: 0),
                  ),
                ),
              ),
              if (footer != null) ...[const SizedBox(height: 4), footer!],
            ],
          ),
        ),
      );
    }
    final large = style == PvFieldStyle.large;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.only(left: large ? 0 : 4, bottom: 8),
          // The field itself carries the label for assistive tech.
          child: ExcludeSemantics(
            child: Text(label, style: large ? labelStyle : text.labelMedium),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(large ? 20 : 18),
            boxShadow: c.shadow,
            border: Border.all(color: c.muted.withValues(alpha: .6)),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: large ? 58 : 54),
            child: Center(
              child: Semantics(
                label: label,
                textField: true,
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  keyboardType: keyboardType,
                  textInputAction: textInputAction,
                  onChanged: onChanged,
                  style: large
                      ? text.titleSmall?.copyWith(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: c.ink,
                        )
                      : text.titleSmall,
                  cursorColor: c.primary,
                  decoration: InputDecoration(
                    isDense: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: large ? 17 : 16,
                    ),
                    suffixText: suffix,
                    suffixStyle: text.labelMedium,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
