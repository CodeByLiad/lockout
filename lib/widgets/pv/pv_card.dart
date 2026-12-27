import 'package:flutter/material.dart';

import '../../theme/lockout_colors.dart';

/// Card surface, radius 28, 1dp hairline border, no shadow.
class PvCard extends StatelessWidget {
  const PvCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 28,
    this.color,
    this.onTap,
    this.semanticLabel,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    Widget result = pvSurface(
      color: color ?? c.card,
      radius: radius,
      shadow: c.shadow,
      border: c.hairline,
      padding: padding,
      onTap: onTap,
      child: child,
    );
    if (semanticLabel != null) {
      result = Semantics(
        label: semanticLabel,
        button: onTap != null,
        container: true,
        child: result,
      );
    }
    return result;
  }
}

enum PvTileTone { yellow, peach, blue, lilac }

/// Neutral tile, radius 24, 1dp hairline border, no shadow.
class PvTile extends StatelessWidget {
  const PvTile({
    super.key,
    required this.tone,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 24,
    this.onTap,
  });

  final PvTileTone tone;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final fill = switch (tone) {
      PvTileTone.yellow => c.tileYellow,
      PvTileTone.peach => c.tilePeach,
      PvTileTone.blue => c.tileBlue,
      PvTileTone.lilac => c.tileLilac,
    };
    return pvSurface(
      color: fill,
      radius: radius,
      shadow: null,
      border: c.hairline,
      padding: padding,
      onTap: onTap,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: c.onTile),
        child: IconTheme.merge(
          data: IconThemeData(color: c.onTile),
          child: child,
        ),
      ),
    );
  }
}

/// Shared rounded surface used by [PvCard] and [PvTile].
Widget pvSurface({
  required Color color,
  required double radius,
  required List<BoxShadow>? shadow,
  Color? border,
  required EdgeInsetsGeometry padding,
  required VoidCallback? onTap,
  required Widget child,
}) {
  final borderRadius = BorderRadius.circular(radius);
  Widget inner = Padding(padding: padding, child: child);
  if (onTap != null) {
    inner = Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: borderRadius,
        onTap: onTap,
        child: inner,
      ),
    );
  }
  return DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: borderRadius,
      boxShadow: shadow,
      border: border == null ? null : Border.all(color: border, width: 1),
    ),
    child: inner,
  );
}
