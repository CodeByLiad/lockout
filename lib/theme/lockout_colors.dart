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
  });

  final Color canvas, card, ink, muted, primary, onPrimary, primarySoft, track;
  final Color tileYellow, tilePeach, tileBlue, tileLilac, onTile;
  final Color warm, success, successSoft, glowStart, glowMid, glowEnd;
  /// Exercise drawings are black line art, so covers keep a light tile in
  /// both themes.
  final Color coverTile;
  final List<BoxShadow> shadow;

  static const light = LockoutColors(
    canvas: Color(0xFFE9EDFB), card: Color(0xFFFFFFFF), ink: Color(0xFF161A33),
    muted: Color(0xFF5E6488), primary: Color(0xFF4664D6), onPrimary: Color(0xFFFFFFFF),
    primarySoft: Color(0xFFDCE4FB), track: Color(0xFFEEF1FC),
    tileYellow: Color(0xFFF5ECB0), tilePeach: Color(0xFFF8D5C4),
    tileBlue: Color(0xFFD3DFFB), tileLilac: Color(0xFFE5DCFB), onTile: Color(0xFF161A33),
    warm: Color(0xFFE8662C), success: Color(0xFF1E7A4C), successSoft: Color(0xFFD6F2E2),
    glowStart: Color(0xFFFF6B2C), glowMid: Color(0xFFFF9B5E), glowEnd: Color(0xFFB9A3F5),
    coverTile: Color(0xFFD3DFFB),
    shadow: [BoxShadow(color: Color(0x1A3A4DA0), blurRadius: 30, offset: Offset(0, 10))],
  );

  static const dark = LockoutColors(
    canvas: Color(0xFF0F1330), card: Color(0xFF1A1F42), ink: Color(0xFFEEF0FF),
    muted: Color(0xFFA3A9D1), primary: Color(0xFF8EA6FF), onPrimary: Color(0xFF0F1330),
    primarySoft: Color(0xFF28305E), track: Color(0xFF252B55),
    tileYellow: Color(0xFF3B3618), tilePeach: Color(0xFF43281C),
    tileBlue: Color(0xFF1F2B5C), tileLilac: Color(0xFF2D2557), onTile: Color(0xFFEEF0FF),
    warm: Color(0xFFFF9A66), success: Color(0xFF7ED3A4), successSoft: Color(0xFF163D2B),
    glowStart: Color(0xFFFF6B2C), glowMid: Color(0xFFE2733F), glowEnd: Color(0xFF8269E6),
    coverTile: Color(0xFFD3DFFB),
    shadow: [BoxShadow(color: Color(0x59000000), blurRadius: 30, offset: Offset(0, 10))],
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
    );
  }
}
