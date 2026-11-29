import 'package:flutter/material.dart';

import '../../theme/lockout_colors.dart';

/// Label-above filled text field: card fill, radius 18, soft shadow, no
/// border, 54dp tall.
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
  });

  final String label;
  final TextEditingController controller;
  final TextInputType? keyboardType;

  /// Trailing unit text, e.g. "kg".
  final String? suffix;
  final ValueChanged<String>? onChanged;
  final TextInputAction? textInputAction;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          // The field itself carries the label for assistive tech.
          child: ExcludeSemantics(child: Text(label, style: text.labelMedium)),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(18),
            boxShadow: c.shadow,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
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
                  style: text.titleSmall,
                  cursorColor: c.primary,
                  decoration: InputDecoration(
                    isDense: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 16,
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
