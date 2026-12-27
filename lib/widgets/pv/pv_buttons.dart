import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/lockout_colors.dart';
import 'pv_press_scale.dart';

enum PvPillTone { ink, primary, outline, soft }

/// Fully round pill button.
class PvPillButton extends StatelessWidget {
  const PvPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.leadingDisc = false,
    this.tone = PvPillTone.ink,
    this.expand = false,
    this.height = 56,
    this.labelSize,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// Draws a 36dp disc in the text colour holding [icon] (the start workout
  /// button).
  final bool leadingDisc;
  final PvPillTone tone;
  final bool expand;
  final double height;

  /// Overrides the label's font size (the 58dp artboard CTAs use 16).
  final double? labelSize;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final (Color fill, Color fg, BorderSide side) = switch (tone) {
      // 60-30-10: the filled pill is the accent's job; `ink` is kept as a name.
      PvPillTone.ink => (c.primary, c.onPrimary, BorderSide.none),
      PvPillTone.primary => (c.primary, c.onPrimary, BorderSide.none),
      PvPillTone.outline => (
          c.card.withValues(alpha: 0),
          c.ink,
          BorderSide(color: c.ink, width: 1.5),
        ),
      PvPillTone.soft => (c.primarySoft, c.ink, BorderSide.none),
    };
    final enabled = onPressed != null;
    final minHeight = math.max(height, 48.0);
    final text = Theme.of(context).textTheme.labelLarge!.copyWith(
      color: fg,
      fontSize: labelSize,
      // Main.dc.html's Start workout pill: 15 w700 beside the disc.
      fontWeight: leadingDisc && icon != null ? FontWeight.w700 : null,
    );
    final shape = StadiumBorder(side: side);
    final disc = leadingDisc && icon != null;

    Widget? lead;
    if (icon != null) {
      lead = disc
          ? Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
              child: Icon(icon, size: 16, color: fill),
            )
          : Icon(icon, size: 20, color: fg);
    }

    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (lead != null) ...[lead, const SizedBox(width: 10)],
        Flexible(
          child: Text(
            label,
            style: text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );

    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: PvPressScale(
        enabled: enabled,
        child: Opacity(
          opacity: enabled ? 1 : 0.5,
          child: Material(
            color: fill,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              customBorder: shape,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: minHeight),
                child: Padding(
                  padding: EdgeInsets.only(left: disc ? 8 : 22, right: 22),
                  child: Align(
                    widthFactor: expand ? null : 1,
                    heightFactor: 1,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: math.max(0, (minHeight - 36) / 2),
                      ),
                      child: content,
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

/// Round icon button, 44dp by default, with a required semantic label.
class PvIconCircle extends StatelessWidget {
  const PvIconCircle({
    super.key,
    required this.icon,
    required this.semanticLabel,
    this.onPressed,
    this.size = 44,
    this.background,
    this.foreground,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final double size;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final enabled = onPressed != null;
    // The drawn circle may be smaller than 48dp; the tap target never is.
    final target = math.max(size, 48.0);
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: semanticLabel,
      excludeSemantics: true,
      child: PvPressScale(
        enabled: enabled,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: SizedBox(
            width: target,
            height: target,
            child: Center(
              child: Opacity(
                opacity: enabled ? 1 : 0.4,
                child: DecoratedBox(
                  // Artboard back circles: white with the card shadow.
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: background == null ? c.shadow : null,
                  ),
                  child: Material(
                  color: background ?? c.card,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onPressed,
                    customBorder: const CircleBorder(),
                    child: SizedBox(
                      width: size,
                      height: size,
                      child: Icon(
                        icon,
                        size: (size * 0.4).clamp(16.0, 22.0),
                        color: foreground ?? c.ink,
                      ),
                    ),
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
