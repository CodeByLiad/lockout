import 'package:flutter/material.dart';

/// Soft Periwinkle colour tokens. The only place besides lockout_theme.dart
/// allowed to name a literal colour.
@immutable
class LockoutColors extends ThemeExtension<LockoutColors> {
  const LockoutColors({
    required this.canvas, required this.card, required this.ink,
    required this.muted, required this.primary, required this.onPrimary,
    required this.primarySoft, required this.track, required this.tileYellow,
    required this.tilePeach, required this.tileBlue, required this.tileLilac,
    required this.onTile, required this.warm, required this.success,
    required this.successSoft, required this.glowStart, required this.glowMid,
    required this.glowEnd, required this.coverTile, required this.shadow,
    required this.hairline,
  });

  final Color canvas, card, ink, muted, primary, onPrimary, primarySoft, track;
  final Color tileYellow, tilePeach, tileBlue, tileLilac, onTile;
  final Color warm, success, successSoft, glowStart, glowMid, glowEnd;
  /// Exercise drawings are black line art, so covers keep a light tile in
  /// both themes.
  final Color coverTile;
  final List<BoxShadow> shadow;
  /// 1dp border that separates a surface from the one below it. Layers are
  /// told apart by luminance steps and this line, not by shadows.
  final Color hairline;

  /// 60-30-10: canvas is ~60% of the screen, card and tile surfaces ~30%, and
  /// the one periwinkle accent ~10% (primary actions, links, active states).
  /// The four `tile*` roles are one neutral surface: they used to be four
  /// pastel hues and are kept as names so call sites need no change. `warm`
  /// and `glow*` follow the accent for the same reason.
  static const light = LockoutColors(
    canvas: Color(0xFFF4F5FA), card: Color(0xFFFFFFFF), ink: Color(0xFF161A33),
    muted: Color(0xFF565C80), primary: Color(0xFF4664D6), onPrimary: Color(0xFFFFFFFF),
    primarySoft: Color(0xFFE3E9FC), track: Color(0xFFE8EBF3),
    tileYellow: Color(0xFFEEF0F7), tilePeach: Color(0xFFEEF0F7),
    tileBlue: Color(0xFFEEF0F7), tileLilac: Color(0xFFEEF0F7), onTile: Color(0xFF161A33),
    warm: Color(0xFF4664D6), success: Color(0xFF1E7A4C), successSoft: Color(0xFFD6F2E2),
    glowStart: Color(0xFF4664D6), glowMid: Color(0xFF4664D6), glowEnd: Color(0xFF4664D6),
    coverTile: Color(0xFFEEF0F7),
    shadow: [],
    hairline: Color(0x1F161A33),
  );

  static const dark = LockoutColors(
    canvas: Color(0xFF0A0B10), card: Color(0xFF12141B), ink: Color(0xFFEEF0FF),
    muted: Color(0xFFA3A9D1), primary: Color(0xFF8EA6FF), onPrimary: Color(0xFF0A0B10),
    primarySoft: Color(0xFF232A4D), track: Color(0xFF232632),
    tileYellow: Color(0xFF1A1D26), tilePeach: Color(0xFF1A1D26),
    tileBlue: Color(0xFF1A1D26), tileLilac: Color(0xFF1A1D26), onTile: Color(0xFFEEF0FF),
    warm: Color(0xFF8EA6FF), success: Color(0xFF7ED3A4), successSoft: Color(0xFF163D2B),
    glowStart: Color(0xFF8EA6FF), glowMid: Color(0xFF8EA6FF), glowEnd: Color(0xFF8EA6FF),
    coverTile: Color(0xFFEEF0F7),
    shadow: [],
    hairline: Color(0x14FFFFFF),
  );

  static LockoutColors of(BuildContext context) =>
      Theme.of(context).extension<LockoutColors>()!;

  @override
  LockoutColors copyWith() => this;

  @override
  LockoutColors lerp(ThemeExtension<LockoutColors>? other, double t) {
    if (other is! LockoutColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return LockoutColors(
      canvas: l(canvas, other.canvas), card: l(card, other.card), ink: l(ink, other.ink),
      muted: l(muted, other.muted), primary: l(primary, other.primary),
      onPrimary: l(onPrimary, other.onPrimary), primarySoft: l(primarySoft, other.primarySoft),
      track: l(track, other.track), tileYellow: l(tileYellow, other.tileYellow),
      tilePeach: l(tilePeach, other.tilePeach), tileBlue: l(tileBlue, other.tileBlue),
      tileLilac: l(tileLilac, other.tileLilac), onTile: l(onTile, other.onTile),
      warm: l(warm, other.warm), success: l(success, other.success),
      successSoft: l(successSoft, other.successSoft), glowStart: l(glowStart, other.glowStart),
      glowMid: l(glowMid, other.glowMid), glowEnd: l(glowEnd, other.glowEnd),
      coverTile: l(coverTile, other.coverTile), shadow: t < 0.5 ? shadow : other.shadow,
      hairline: l(hairline, other.hairline),
    );
  }
}
