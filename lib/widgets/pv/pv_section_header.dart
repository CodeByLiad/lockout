import 'package:flutter/material.dart';

import '../../theme/lockout_colors.dart';

/// Section title with an optional trailing text action.
class PvSectionHeader extends StatelessWidget {
  const PvSectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    return Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(title, style: text.titleMedium),
          ),
        ),
        if (actionLabel != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              foregroundColor: c.primary,
              minimumSize: const Size(48, 48),
              shape: const StadiumBorder(),
            ),
            child: Text(
              actionLabel!,
              style: text.labelMedium!.copyWith(color: c.primary),
            ),
          ),
      ],
    );
  }
}
