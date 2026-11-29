import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/theme/lockout_colors.dart';
import 'package:lockout/theme/lockout_theme.dart';

double _lum(Color c) => c.computeLuminance();
double _contrast(Color a, Color b) {
  final x = _lum(a), y = _lum(b);
  final hi = x > y ? x : y, lo = x > y ? y : x;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('light theme carries the light tokens and the bundled font', () {
    final t = LockoutTheme.build(Brightness.light);
    final c = t.extension<LockoutColors>()!;
    expect(t.brightness, Brightness.light);
    expect(c.canvas, const Color(0xFFE9EDFB));
    expect(c.primary, const Color(0xFF4664D6));
    expect(t.scaffoldBackgroundColor, c.canvas);
    expect(t.textTheme.bodyMedium!.fontFamily, LockoutTheme.fontFamily);
    expect(LockoutTheme.fontFamily, 'PlusJakartaSans');
  });

  test('dark theme carries the dark tokens', () {
    final t = LockoutTheme.build(Brightness.dark);
    final c = t.extension<LockoutColors>()!;
    expect(t.brightness, Brightness.dark);
    expect(c.canvas, const Color(0xFF0F1330));
    expect(c.primary, const Color(0xFF8EA6FF));
  });

  for (final c in [LockoutColors.light, LockoutColors.dark]) {
    test('text pairs meet 4.5:1 (${c == LockoutColors.light ? 'light' : 'dark'})', () {
      expect(_contrast(c.ink, c.canvas), greaterThanOrEqualTo(4.5));
      expect(_contrast(c.ink, c.card), greaterThanOrEqualTo(4.5));
      expect(_contrast(c.muted, c.card), greaterThanOrEqualTo(4.5));
      expect(_contrast(c.onPrimary, c.primary), greaterThanOrEqualTo(4.5));
      for (final tile in [c.tileYellow, c.tilePeach, c.tileBlue, c.tileLilac]) {
        expect(_contrast(c.onTile, tile), greaterThanOrEqualTo(4.5));
      }
      expect(_contrast(c.success, c.card), greaterThanOrEqualTo(4.5));
    });
  }

  test('no uppercase text styles in the theme', () {
    final t = LockoutTheme.build(Brightness.light).textTheme;
    for (final s in [t.labelSmall, t.labelMedium, t.labelLarge, t.titleSmall]) {
      expect(s!.letterSpacing ?? 0, lessThan(1.0));
    }
  });
}
