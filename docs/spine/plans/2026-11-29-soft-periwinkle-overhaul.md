# Soft Periwinkle Overhaul Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use subagent-driven-dev (recommended) or executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace Lockout's Material 3 Expressive UI with the approved Soft Periwinkle design, add a one-screen plan builder, rebuild onboarding (welcome + 3 steps + targets) and add exercise covers with an in-app player (Everkinetic drawings + line-art muscle map).

**Architecture:** A new token layer (`LockoutColors` theme extension + `LockoutTheme.build(Brightness)`) feeds a new widget catalog under `lib/widgets/pv/` (`Pv*` prefix). Screens are rebuilt one at a time on that catalog. A pure `PlanDraft` model plus a transactional `PlanRepository` replace the multi-sheet routine flow. Exercise media is a static mapping table + bundled PNGs + vendored muscle polygons drawn by a `CustomPainter`.

**Tech Stack:** Flutter 3.47.2 / Dart 3.13.2 (`C:\src\flutter\bin\flutter.bat`, not on PATH), sqflite (schema v4, unchanged), bundled fonts.

**Visual source of truth:** `docs/design/soft-periwinkle-preview/*.dc.html` (the approved gallery, also live at https://claude.ai/artifact/6E1AJY9uxaRgYL7NK55ukE). Every screen task names the artboard file to match. Read its markup for exact sizes, radii, colours and copy. Sample numbers in the artboards are illustrative; real screens show real data.

## Global Constraints

- Spec: `docs/spine/specs/2026-11-29-soft-periwinkle-overhaul-design.md` (approved 2026-11-29).
- Offline only. No new runtime network calls. The YouTube link opens externally only when the user taps it.
- Database schema version 4 is untouched. Backup/restore format unchanged.
- Preserve all user data, the active routine, history and settings.
- No new package dependencies. `material_new_shapes` is REMOVED in Task 16.
- Colours resolve only through `Theme.of(context).colorScheme` or `LockoutColors.of(context)`. No `Color(0x...)` outside `lib/theme/lockout_colors.dart` and `lib/theme/lockout_theme.dart`; no `Colors.white/black/grey` in screens or widgets.
- Sentence case everywhere. No all-caps text, no uppercase text style.
- Font: Plus Jakarta Sans, bundled static weights 400/500/600/700/800 under `assets/fonts/`. No `google_fonts`.
- Week runs Saturday to Friday in reporting and in the builder's weekday toggles.
- Theme choice is System / Light / Dark only. `theme_key` stores `brightness|accent|style` today; migration keeps only the brightness part and never clears the setting.
- Text contrast at least 4.5:1 (3:1 for 24px+ bold).
- Tests run serially: `C:\src\flutter\bin\flutter.bat test --concurrency=1`. Test-first for every task.
- Device QA early: emulator `lockout_qa` (API 36) and the user's Pixel 10 Pro; also 360dp width at 1.5x text. In Git Bash use `MSYS_NO_PATHCONV=1` and `//sdcard/` paths.
- Commit messages: Conventional Commits, lower-case scope, imperative, e.g. `feat(theme): add soft periwinkle tokens`. Commit per task on branch `feat/soft-periwinkle-overhaul`. Never push, open a PR or publish unless the user asks.
- Licences: Everkinetic drawings CC BY-SA 4.0 (attribution + licence text shipped); react-body-highlighter polygons MIT (licence text shipped).

**Security constraints** (from the security standard, as they apply to an offline single-user app):
- All SQL goes through sqflite parameter binding (`where: 'id = ?', whereArgs: [...]`); never interpolate values into SQL.
- No secrets in source, assets or logs.
- Tests use the in-memory test database (`useTestDatabase()` in `test/overhaul_test_support.dart`), never the device database.
- External URLs: only `https://www.youtube.com/...` built from a fixed prefix plus `Uri.encodeQueryComponent(name)`, opened through the existing `externalLauncher` seam.

---

## File structure and seams

| Module | Files | Seam (public interface) |
|---|---|---|
| Tokens | `lib/theme/lockout_colors.dart` | `class LockoutColors extends ThemeExtension<LockoutColors>`; `static LockoutColors of(BuildContext)`; `static const light`, `static const dark` |
| Theme | `lib/theme/lockout_theme.dart` (rewritten) | `static ThemeData build(Brightness b)`; `static const fontFamily = 'PlusJakartaSans'` |
| Theme controller | `lib/theme/theme_controller.dart` (trimmed) | `ThemeController.instance`, `brightnessChoice`, `lightTheme`, `darkTheme`, `themeMode`, `load()`, `selectBrightness()` |
| Catalog | `lib/widgets/pv/*.dart` | `PvCard`, `PvTile`, `PvPillButton`, `PvIconCircle`, `PvSunsetGlow`, `PvSectionHeader`, `PvNavBar`, `PvStepper`, `PvSegmented`, `PvCapsuleBars`, `PvRing`, `PvHalfGauge`, `PvField`, `PvProgressDots` |
| Plan draft | `lib/services/plan_draft.dart` | `PlanDraft`, `DraftDay`, `DraftExercise` (immutable, pure) |
| Plan storage | `lib/services/plan_repository.dart` | `PlanRepository.load(String routineId) → Future<PlanDraft>`, `PlanRepository.save(PlanDraft) → Future<String>` |
| Exercise media | `lib/data/exercise_media.dart`, `lib/data/muscle_polygons.dart`, `assets/exercises/*.png` | `ExerciseMedia.forName(String) → ExerciseMediaInfo`; `MuscleRegion` enum; `MusclePolygons.front/back` |
| Muscle map | `lib/widgets/pv/pv_muscle_map.dart` | `PvMuscleMap({primary, secondary, view})` |
| Cover | `lib/widgets/pv/pv_exercise_cover.dart` | `PvExerciseCover({name, size, showPlay})` |
| Player | `lib/screens/exercise_player_screen.dart` | `ExercisePlayerScreen({exerciseName, sets?, repsMin?, repsMax?, restS?, videoUrl, externalLauncher?})` |
| Builder | `lib/screens/plan_builder_screen.dart` | `PlanBuilderScreen({String? routineId})`, returns saved routine id via `Navigator.pop` |

---

### Task 1: Soft Periwinkle tokens, font and theme

**Files:**
- Create: `lib/theme/lockout_colors.dart`
- Rewrite: `lib/theme/lockout_theme.dart`
- Modify: `lib/theme/theme_controller.dart`, `pubspec.yaml` (fonts), `lib/main.dart` (no API change expected)
- Add: `assets/fonts/PlusJakartaSans-{Regular,Medium,SemiBold,Bold,ExtraBold}.ttf`, `assets/fonts/OFL-PlusJakartaSans.txt`
- Test: `test/soft_theme_test.dart` (new); update `test/theme_controller_test.dart`, `test/fonts_bundled_test.dart`

**Interfaces:**
- Produces:
  - `class LockoutColors extends ThemeExtension<LockoutColors>` with fields `Color canvas, card, ink, muted, primary, onPrimary, primarySoft, track, tileYellow, tilePeach, tileBlue, tileLilac, onTile, warm, success, successSoft, glowStart, glowMid, glowEnd, coverTile` and `List<BoxShadow> shadow`.
  - `static const LockoutColors light`, `static const LockoutColors dark`, `static LockoutColors of(BuildContext context)`.
  - `LockoutTheme.build(Brightness brightness) → ThemeData`, `LockoutTheme.fontFamily`.
  - `ThemeController`: keeps `brightnessChoice`, `lightTheme`, `darkTheme`, `themeMode`, `load()`, `selectBrightness()`, `readStoredChoice`, `resetForTest()`. Removes `accent`, `style`, `selectAccent`, `selectStyle`.

- [ ] **Step 1: Fetch the font files (one-time, build-time only)**

Run in Git Bash from the repo root:
```bash
mkdir -p /tmp/pjs && cd /tmp/pjs
curl -sfL -o pjs.zip https://github.com/tokotype/PlusJakartaSans/releases/download/2.7.1/PlusJakartaSans-2.7.1.zip
unzip -o -q pjs.zip
ls -R | grep -E "PlusJakartaSans-(Regular|Medium|SemiBold|Bold|ExtraBold)\.ttf"
```
Copy those five static TTFs to `assets/fonts/` with exactly the names listed in Files, and the zip's `OFL.txt` to `assets/fonts/OFL-PlusJakartaSans.txt`. If the release URL 404s, list releases with `gh api repos/tokotype/PlusJakartaSans/releases --jq '.[0].assets[].browser_download_url'` and use the newest zip. Never ship the variable font.

- [ ] **Step 2: Write the failing tests**

`test/soft_theme_test.dart`:
```dart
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
```

Update `test/theme_controller_test.dart`: delete every accent/style test; keep and add:
```dart
test('legacy three-part key keeps only brightness', () async {
  ThemeController.readStoredChoice = () async => 'dark|violet|expressive';
  await ThemeController.instance.load();
  expect(ThemeController.instance.brightnessChoice, LockoutBrightnessChoice.dark);
  expect(ThemeController.instance.themeMode, ThemeMode.dark);
});

test('pre-scheme legacy key maps to its brightness', () async {
  ThemeController.readStoredChoice = () async => 'paper';
  await ThemeController.instance.load();
  expect(ThemeController.instance.brightnessChoice, LockoutBrightnessChoice.light);
});

test('junk falls back to system', () async {
  ThemeController.readStoredChoice = () async => '???';
  await ThemeController.instance.load();
  expect(ThemeController.instance.brightnessChoice, LockoutBrightnessChoice.system);
});
```
(Keep the file's existing `setUp` that calls `resetForTest()` and `useTestDatabase()`.)

Update `test/fonts_bundled_test.dart` so it asserts the five Plus Jakarta Sans files exist in `assets/fonts/` and are declared in `pubspec.yaml` under family `PlusJakartaSans` with weights 400/500/600/700/800, and that `OFL-PlusJakartaSans.txt` exists.

- [ ] **Step 3: Run tests to verify they fail**

Run: `C:\src\flutter\bin\flutter.bat test --concurrency=1 test/soft_theme_test.dart test/theme_controller_test.dart test/fonts_bundled_test.dart`
Expected: FAIL (`lockout_colors.dart` not found).

- [ ] **Step 4: Implement `lib/theme/lockout_colors.dart`**

```dart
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
```
If a contrast assertion fails, darken/lighten the failing token minimally and update the spec's token list in the same commit.

- [ ] **Step 5: Rewrite `lib/theme/lockout_theme.dart`**

Keep the existing spacing/radius constants that other files still import (grep `LockoutTheme\.` before deleting any). Replace the colour and font parts:
```dart
static const String fontFamily = 'PlusJakartaSans';

static ThemeData build(Brightness brightness) {
  final c = brightness == Brightness.light ? LockoutColors.light : LockoutColors.dark;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.primary, onPrimary: c.onPrimary,
    primaryContainer: c.primarySoft, onPrimaryContainer: c.ink,
    secondary: c.warm, onSecondary: c.onPrimary,
    secondaryContainer: c.tilePeach, onSecondaryContainer: c.onTile,
    tertiary: c.success, onTertiary: c.onPrimary,
    tertiaryContainer: c.successSoft, onTertiaryContainer: c.ink,
    error: brightness == Brightness.light ? const Color(0xFFB3261E) : const Color(0xFFF2B8B5),
    onError: brightness == Brightness.light ? const Color(0xFFFFFFFF) : const Color(0xFF601410),
    surface: c.card, onSurface: c.ink, onSurfaceVariant: c.muted,
    surfaceContainerLowest: c.card, surfaceContainerLow: c.card,
    surfaceContainer: c.track, surfaceContainerHigh: c.track,
    surfaceContainerHighest: c.primarySoft,
    outline: c.muted, outlineVariant: c.track,
    shadow: const Color(0xFF000000), scrim: const Color(0xFF000000),
    inverseSurface: c.ink, onInverseSurface: c.card, inversePrimary: c.primarySoft,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: fontFamily);
  TextStyle s(double size, FontWeight w, {double h = 1.3, double ls = 0}) =>
      TextStyle(fontFamily: fontFamily, fontSize: size, fontWeight: w, height: h,
          letterSpacing: ls, color: c.ink);
  final text = TextTheme(
    displaySmall: s(36, FontWeight.w800, h: 1.08, ls: -1.0),
    headlineLarge: s(32, FontWeight.w800, h: 1.1, ls: -0.9),
    headlineMedium: s(30, FontWeight.w800, h: 1.1, ls: -0.8),
    headlineSmall: s(26, FontWeight.w800, h: 1.15, ls: -0.5),
    titleLarge: s(22, FontWeight.w800, h: 1.2, ls: -0.4),
    titleMedium: s(17, FontWeight.w800),
    titleSmall: s(15, FontWeight.w700),
    bodyLarge: s(16, FontWeight.w500, h: 1.5),
    bodyMedium: s(14, FontWeight.w500, h: 1.45),
    bodySmall: s(12, FontWeight.w600, h: 1.4).copyWith(color: c.muted),
    labelLarge: s(15, FontWeight.w800),
    labelMedium: s(13, FontWeight.w700).copyWith(color: c.muted),
    labelSmall: s(11, FontWeight.w700).copyWith(color: c.muted),
  );
  return base.copyWith(
    scaffoldBackgroundColor: c.canvas,
    textTheme: text,
    extensions: [c],
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(backgroundColor: c.canvas, foregroundColor: c.ink,
        elevation: 0, scrolledUnderElevation: 0, centerTitle: false,
        titleTextStyle: text.titleMedium),
    snackBarTheme: SnackBarThemeData(backgroundColor: c.ink,
        contentTextStyle: text.bodyMedium!.copyWith(color: c.card),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
    dialogTheme: DialogThemeData(backgroundColor: c.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28))),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: c.card,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)))),
  );
}
```
Delete `textThemeFor`, `countdown`, `numeric` only after grepping callers; if callers remain, re-implement them on top of `fontFamily` with tabular figures (`FontFeature.tabularFigures()`) instead of JetBrains Mono, and keep their signatures.

- [ ] **Step 6: Trim `lib/theme/theme_controller.dart`**

Remove `_accent`, `_style`, their getters/selectors, and the `accents.dart`/`scheme_style.dart`/`palette.dart` imports. `_themeFor(b)` becomes `LockoutTheme.build(b)`. `_resolve(String saved)` returns only `LockoutBrightnessChoice`:
```dart
static LockoutBrightnessChoice _resolve(String saved) {
  if (saved.contains(_separator)) {
    return LockoutBrightnessChoice.byKey(saved.split(_separator).first);
  }
  return _legacyBrightness[_preSchemeKeys[saved] ?? saved] ??
      LockoutBrightnessChoice.system;
}
```
Keep the existing `_preSchemeKeys`/`_legacyBrightness` tables. `_encode` keeps writing the three-part form `'${b.key}|lime|tonal'` so older backups stay readable by older builds; the canonical-rewrite logic in `load()` stays.

- [ ] **Step 7: Declare the font in `pubspec.yaml`**

Replace the three old families with:
```yaml
  fonts:
    - family: PlusJakartaSans
      fonts:
        - asset: assets/fonts/PlusJakartaSans-Regular.ttf
          weight: 400
        - asset: assets/fonts/PlusJakartaSans-Medium.ttf
          weight: 500
        - asset: assets/fonts/PlusJakartaSans-SemiBold.ttf
          weight: 600
        - asset: assets/fonts/PlusJakartaSans-Bold.ttf
          weight: 700
        - asset: assets/fonts/PlusJakartaSans-ExtraBold.ttf
          weight: 800
```
Leave the old TTFs on disk until Task 16 (old widgets still reference family names until rebuilt; unknown families fall back harmlessly).

- [ ] **Step 8: Run tests**

Run: `C:\src\flutter\bin\flutter.bat test --concurrency=1 test/soft_theme_test.dart test/theme_controller_test.dart test/fonts_bundled_test.dart test/backup_roundtrip_test.dart`
Expected: PASS. Then run the full suite once and record which old tests fail because they assert the old palette/accent picker (`palette_test`, `accents_test`, `contrast_matrix_test`, `theme_picker_test`, `lockout_theme_test`, `expressive_contract_test`, `lockout_shapes_test`). Delete tests that only cover removed API (`accents_test`, `palette_test`, `contrast_matrix_test`, accent/style cases in `theme_picker_test`); leave the rest for the tasks that rebuild their screens. List them in the commit body.

- [ ] **Step 9: Commit**
```bash
git add lib/theme pubspec.yaml assets/fonts test
git commit -m "feat(theme): add soft periwinkle tokens and plus jakarta sans"
```

---

### Task 2: Core catalog widgets

**Files:**
- Create: `lib/widgets/pv/pv_card.dart` (`PvCard`, `PvTile`), `lib/widgets/pv/pv_buttons.dart` (`PvPillButton`, `PvIconCircle`), `lib/widgets/pv/pv_glow.dart` (`PvSunsetGlow`), `lib/widgets/pv/pv_section_header.dart`, `lib/widgets/pv/pv_stepper.dart`, `lib/widgets/pv/pv_segmented.dart`, `lib/widgets/pv/pv_field.dart`, `lib/widgets/pv/pv.dart` (barrel export)
- Test: `test/pv_catalog_test.dart`

**Interfaces:**
- Consumes: `LockoutColors.of(context)` (Task 1).
- Produces (exact signatures):
```dart
class PvCard extends StatelessWidget {
  const PvCard({super.key, required this.child, this.padding = const EdgeInsets.all(16),
      this.radius = 28, this.color, this.onTap, this.semanticLabel});
}
enum PvTileTone { yellow, peach, blue, lilac }
class PvTile extends StatelessWidget {
  const PvTile({super.key, required this.tone, required this.child,
      this.padding = const EdgeInsets.all(16), this.radius = 24, this.onTap});
}
enum PvPillTone { ink, primary, outline, soft }
class PvPillButton extends StatelessWidget {
  const PvPillButton({super.key, required this.label, required this.onPressed,
      this.icon, this.leadingDisc = false, this.tone = PvPillTone.ink,
      this.expand = false, this.height = 56});
}
class PvIconCircle extends StatelessWidget {
  const PvIconCircle({super.key, required this.icon, required this.semanticLabel,
      this.onPressed, this.size = 44, this.background, this.foreground});
}
class PvSunsetGlow extends StatelessWidget {
  const PvSunsetGlow({super.key, required this.size, this.alignment = Alignment.bottomLeft,
      this.offset = Offset.zero});
}
class PvSectionHeader extends StatelessWidget {
  const PvSectionHeader({super.key, required this.title, this.actionLabel, this.onAction});
}
class PvStepper extends StatelessWidget {
  const PvStepper({super.key, required this.value, required this.onChanged,
      this.min = 1, this.max = 20, required this.semanticNoun});
}
class PvSegmented<T> extends StatelessWidget {
  const PvSegmented({super.key, required this.options, required this.selected,
      required this.onChanged, required this.label});
  // options: List<(T value, String label)>
}
class PvField extends StatelessWidget {
  const PvField({super.key, required this.label, required this.controller,
      this.keyboardType, this.suffix, this.onChanged, this.textInputAction, this.focusNode});
}
```

Visual rules (from `Main.dc.html`, `Builder.dc.html`, `Settings.dc.html`): card radius 28 with `LockoutColors.shadow`; tiles radius 24, no shadow; pill buttons fully round, `ink` tone = `c.ink` fill with `c.card` text (dark theme: light pill, dark text, which falls out of the tokens); `leadingDisc` draws a 36dp circle in the text colour holding the icon (the "Start workout" button); icon circles 44dp; glow is a `DecoratedBox` with `RadialGradient([glowStart, glowMid, glowEnd.withValues(alpha:.75), glowEnd.withValues(alpha:0)], stops [0,.32,.62,.78])` inside an `ImageFiltered(ImageFilter.blur(sigmaX: 8, sigmaY: 8))`, wrapped in `IgnorePointer` and `ExcludeSemantics`. Press feedback: pills and circles scale to 0.97 over 120ms (`AnimatedScale`), skipped when `MediaQuery.disableAnimations`.

- [ ] **Step 1: Write the failing tests**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/theme/lockout_colors.dart';
import 'package:lockout/theme/lockout_theme.dart';
import 'package:lockout/widgets/pv/pv.dart';

Widget host(Widget child, {Brightness b = Brightness.light}) => MaterialApp(
    theme: LockoutTheme.build(b), home: Scaffold(body: Center(child: child)));

void main() {
  testWidgets('PvPillButton fires and exposes its label', (t) async {
    var taps = 0;
    await t.pumpWidget(host(PvPillButton(label: 'Start workout', onPressed: () => taps++)));
    await t.tap(find.text('Start workout'));
    expect(taps, 1);
    expect(find.bySemanticsLabel('Start workout'), findsOneWidget);
  });

  testWidgets('PvPillButton is at least 48dp tall', (t) async {
    await t.pumpWidget(host(PvPillButton(label: 'Go', onPressed: () {}, height: 44)));
    expect(t.getSize(find.byType(PvPillButton)).height, greaterThanOrEqualTo(48));
  });

  testWidgets('PvIconCircle requires and exposes a semantic label', (t) async {
    await t.pumpWidget(host(PvIconCircle(icon: Icons.add, semanticLabel: 'Add', onPressed: () {})));
    expect(find.bySemanticsLabel('Add'), findsOneWidget);
  });

  testWidgets('PvTile uses the tone colour from the tokens', (t) async {
    await t.pumpWidget(host(const PvTile(tone: PvTileTone.peach, child: Text('x'))));
    final box = t.widget<DecoratedBox>(find.descendant(
        of: find.byType(PvTile), matching: find.byType(DecoratedBox)).first);
    expect((box.decoration as BoxDecoration).color, LockoutColors.light.tilePeach);
  });

  testWidgets('PvStepper clamps to min and max', (t) async {
    var v = 1;
    await t.pumpWidget(host(StatefulBuilder(builder: (c, set) => PvStepper(
        value: v, min: 1, max: 2, semanticNoun: 'sets',
        onChanged: (n) => set(() => v = n)))));
    await t.tap(find.bySemanticsLabel('Fewer sets'));
    expect(v, 1);
    await t.tap(find.bySemanticsLabel('More sets'));
    await t.tap(find.bySemanticsLabel('More sets'));
    expect(v, 2);
  });

  testWidgets('PvSegmented reports the tapped option', (t) async {
    String sel = 'system';
    await t.pumpWidget(host(StatefulBuilder(builder: (c, set) => PvSegmented<String>(
        label: 'Theme', selected: sel,
        options: const [('system', 'System'), ('light', 'Light'), ('dark', 'Dark')],
        onChanged: (v) => set(() => sel = v)))));
    await t.tap(find.text('Dark'));
    await t.pump();
    expect(sel, 'dark');
  });

  testWidgets('PvSunsetGlow is invisible to semantics and taps', (t) async {
    await t.pumpWidget(host(const SizedBox(width: 200, height: 200,
        child: PvSunsetGlow(size: Size(200, 200)))));
    expect(find.descendant(of: find.byType(PvSunsetGlow),
        matching: find.byType(IgnorePointer)), findsWidgets);
  });
}
```

- [ ] **Step 2: Run to verify failure**

Run: `C:\src\flutter\bin\flutter.bat test --concurrency=1 test/pv_catalog_test.dart`
Expected: FAIL (`pv.dart` not found).

- [ ] **Step 3: Implement the widgets**

Implement each class with exactly the constructor above. Requirements the tests and design rely on:
- `PvCard`/`PvTile` build `DecoratedBox(decoration: BoxDecoration(color: ..., borderRadius: BorderRadius.circular(radius), boxShadow: card ? c.shadow : null))` then `Padding`; when `onTap` is set wrap in `Material(type: MaterialType.transparency)` + `InkWell(borderRadius: ...)`.
- `PvTile` colour: `switch (tone) { PvTileTone.yellow => c.tileYellow, PvTileTone.peach => c.tilePeach, PvTileTone.blue => c.tileBlue, PvTileTone.lilac => c.tileLilac }`, text colour `c.onTile` via `DefaultTextStyle.merge`.
- `PvPillButton` wraps in `Semantics(button: true, label: label, excludeSemantics: true)` and `ConstrainedBox(constraints: BoxConstraints(minHeight: max(height, 48)))`.
- `PvStepper` buttons have semantics labels `'Fewer $semanticNoun'` / `'More $semanticNoun'`; the value text is a live region (`Semantics(liveRegion: true)`).
- `PvSegmented` uses `Semantics(inMutuallyExclusiveGroup: true, selected: ...)` per option; selected option fill `c.ink`, text `c.card`; container `c.card` with radius 24 and shadow.
- `PvField` label above (labelMedium), filled field radius 18 with `c.card` fill and shadow, no border, 54dp tall, `TextStyle` titleSmall.
- `pv.dart` exports every file in `lib/widgets/pv/`.

- [ ] **Step 4: Run tests to pass**

Run: `C:\src\flutter\bin\flutter.bat test --concurrency=1 test/pv_catalog_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**
```bash
git add lib/widgets/pv test/pv_catalog_test.dart
git commit -m "feat(ui): add soft periwinkle core widgets"
```

---

### Task 3: Floating pill navigation in the main shell

**Files:**
- Create: `lib/widgets/pv/pv_nav_bar.dart`
- Modify: `lib/screens/main_screen.dart` (swap `NvAppNavigation` for `PvNavBar`; keep `NvAppNavigation.visibleTabs` as the tab source until Task 16 moves it into `pv_nav_bar.dart`)
- Test: `test/pv_nav_bar_test.dart`; update `test/main_screen_test.dart`

**Interfaces:**
- Consumes: `NavTabDef` list from `NvAppNavigation.visibleTabs(foodTabEnabled:)` (fields `id`, `label`, `icon`, `selectedIcon`).
- Produces:
```dart
class PvNavBar extends StatelessWidget {
  const PvNavBar({super.key, required this.tabs, required this.currentIndex,
      required this.onTap});
  final List<NavTabDef> tabs; final int currentIndex; final ValueChanged<int> onTap;
  static const double reservedHeight = 112; // bar 68 + bottom inset 22 + gap
}
```

Design (`Main.dc.html` `.nav`): floating, 24dp side inset, 22dp from bottom (plus `MediaQuery.viewPadding.bottom`), 68dp tall, radius 34, `c.card` with a stronger shadow. Inactive tab: 48dp circle `c.track` with `c.muted` icon, semantics label = tab label, `selected: false`. Active tab: 48dp-tall pill `c.primary` with icon + label in `c.onPrimary`, `selected: true`. The active pill animates width with `AnimatedSize` (250ms, `Curves.easeOutCubic`; instant under reduced motion). Screens add `PvNavBar.reservedHeight` bottom padding to scrollables; `NvAppNavigation.lastRenderedHeight.value` is set to `reservedHeight` so the undo banner keeps clearing the bar.

- [ ] **Step 1: Write the failing test**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/theme/lockout_theme.dart';
import 'package:lockout/widgets/house/nv_app_navigation.dart';
import 'package:lockout/widgets/pv/pv_nav_bar.dart';

void main() {
  Widget host(int index, ValueChanged<int> onTap, {bool food = true}) => MaterialApp(
      theme: LockoutTheme.build(Brightness.light),
      home: Scaffold(body: Stack(children: [Align(alignment: Alignment.bottomCenter,
          child: PvNavBar(tabs: NvAppNavigation.visibleTabs(foodTabEnabled: food),
              currentIndex: index, onTap: onTap))])));

  testWidgets('only the active tab shows its label text', (t) async {
    await t.pumpWidget(host(0, (_) {}));
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Training'), findsNothing);
    expect(find.bySemanticsLabel('Training'), findsOneWidget);
  });

  testWidgets('tapping an inactive tab reports its index', (t) async {
    int? tapped;
    await t.pumpWidget(host(0, (i) => tapped = i));
    await t.tap(find.bySemanticsLabel('Progress'));
    expect(tapped, 2);
  });

  testWidgets('food tab disappears when disabled', (t) async {
    await t.pumpWidget(host(0, (_) {}, food: false));
    expect(find.bySemanticsLabel('Food'), findsNothing);
  });

  testWidgets('fits 360dp at 1.5x text without overflow', (t) async {
    t.view.physicalSize = const Size(360 * 3, 800 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MediaQuery(data: const MediaQueryData(
        size: Size(360, 800), textScaler: TextScaler.linear(1.5)), child: host(1, (_) {})));
    expect(t.takeException(), isNull);
  });
}
```
In `test/main_screen_test.dart`, replace finders for `NvAppNavigation`/`NvNavigationBar` with `PvNavBar` and tab taps with `find.bySemanticsLabel('<Tab label>')`.

- [ ] **Step 2: Run to fail** — `C:\src\flutter\bin\flutter.bat test --concurrency=1 test/pv_nav_bar_test.dart` → FAIL (file missing).
- [ ] **Step 3: Implement `PvNavBar`** per the design notes; in `main_screen.dart` replace the `NvAppNavigation(...)` call (around line 170) with `PvNavBar(tabs: tabs, currentIndex: index, onTap: (i) => _go(tabs[i].id))`, positioned in a `Stack` over the `IndexedStack` instead of `bottomNavigationBar`, so content scrolls behind it. Restyle the "Workout in progress / Resume" strip as a `PvCard` (ink fill, radius 24) sitting directly above the bar.
- [ ] **Step 4: Run** `C:\src\flutter\bin\flutter.bat test --concurrency=1 test/pv_nav_bar_test.dart test/main_screen_test.dart` → PASS.
- [ ] **Step 5: Device check (early QA gate).** `C:\src\flutter\bin\flutter.bat build apk --debug`, `adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk`, screenshot light and dark (`MSYS_NO_PATHCONV=1 adb exec-out screencap -p > .spine/qa/pv-nav-light.png`). Compare against `Main.dc.html`'s nav. Fix before continuing.
- [ ] **Step 6: Commit** `git commit -m "feat(nav): add floating pill navigation"`

---

### Task 4: Today screen rebuild

**Files:**
- Modify: `lib/screens/today_tab.dart` (pre-session view only: header, hero, tiles, week, recent). The live-session view is Task 11.
- Create: `lib/widgets/pv/pv_capsule_bars.dart`
- Test: `test/pv_today_test.dart`; update `test/today_tab_test.dart`, `test/today_pre_session_test.dart`, `test/home_composition_test.dart` (replace finders of removed Nv widgets with the new texts/semantics; keep behavioural assertions)

**Interfaces:**
- Consumes: Task 2 catalog, Task 3 `PvNavBar.reservedHeight`; existing `TodayTab` constructor (`onNavigate`, `onOpenSettings`, `foodTabEnabled`, `presentSessionAsRoute`, `onSessionChanged`) and its data loading (unchanged).
- Produces:
```dart
class PvCapsuleBars extends StatelessWidget {
  const PvCapsuleBars({super.key, required this.bars, this.height = 56, this.barWidth = 22,
      required this.semanticLabel});
  final List<PvBar> bars;
}
class PvBar {
  const PvBar({required this.label, required this.fraction, this.highlight = false,
      this.faded = false, this.tooltip});
  final String label; final double fraction; final bool highlight, faded; final String? tooltip;
}
```

Composition (match `Main.dc.html` / `TodayDark.dc.html`):
1. Header: date (`labelMedium`, e.g. "Sunday, 29 November") over "Hi, {firstName}" (`headlineLarge`); when the profile has no name use "Hi there". Right: reminders `PvIconCircle` (card fill) and profile `PvIconCircle` (primary fill, first initial) → `onOpenSettings`.
2. Hero `PvCard` with `PvSunsetGlow` bottom-left: "Today's workout" + "Day n of m" chip, day name (`headlineSmall`), "{x} exercises · {sets} sets · about {min} min", `PvPillButton(label: 'Start workout', leadingDisc: true, icon: Icons.play_arrow_rounded)` + preview `PvIconCircle` (opens Training on today's day). Rest day: "Rest day" title, "Recover today. Next: {day name} on {weekday}." and no start button. No plan: "No plan yet" + `PvPillButton('Build a plan')` → `PlanBuilderScreen` (Task 6; until then route to the Training tab).
3. Two `PvTile`s: yellow "Calories left" (hidden when Food disabled; then the weight tile spans the row) and blue "Weight".
4. Week `PvCard`: "This week", "{done} / {planned} workouts", Saturday–Friday date range in `c.success`, `PvCapsuleBars` with 7 bars Sat→Fri: completed = full `primary`, today = full `warm` with highlight, planned future = 30% faded, rest = empty track.
5. "Recent" `PvSectionHeader` with "See all" → Progress; latest completed session as a `PvCard` row (peach icon tile, name, "{weekday d Mon} · {min} min · {kcal} kcal", "Done" chip in `successSoft`/`success`).
6. Bottom padding `PvNavBar.reservedHeight`.

- [ ] **Step 1: Write the failing test**

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/screens/today_tab.dart';
import 'overhaul_test_support.dart';
import 'test_helpers.dart';

void main() {
  useTestDatabase();

  testWidgets('greets by name and shows today\'s workout hero', (t) async {
    await seedProfileName('Liad');            // helper added in this task
    await seedWeekdayPlanWithToday('Chest & Back', exercises: 7, sets: 15);
    await pumpPage(t, TodayTab(onNavigate: (_, {segment}) {}));
    await settle(t);
    expect(find.text('Hi, Liad'), findsOneWidget);
    expect(find.text('Chest & Back'), findsOneWidget);
    expect(find.bySemanticsLabel('Start workout'), findsOneWidget);
  });

  testWidgets('rest day hides the start button', (t) async {
    await seedWeekdayPlanWithRestToday();
    await pumpPage(t, TodayTab(onNavigate: (_, {segment}) {}));
    await settle(t);
    expect(find.text('Rest day'), findsOneWidget);
    expect(find.bySemanticsLabel('Start workout'), findsNothing);
  });

  testWidgets('week bars run Saturday to Friday', (t) async {
    await seedWeekdayPlanWithToday('Chest & Back', exercises: 1, sets: 1);
    await pumpPage(t, TodayTab(onNavigate: (_, {segment}) {}));
    await settle(t);
    final labels = t.widgetList<Text>(find.descendant(
        of: find.byType(PvCapsuleBars), matching: find.byType(Text)))
        .map((w) => w.data).toList();
    expect(labels, ['S', 'S', 'M', 'T', 'W', 'T', 'F']);
  });

  testWidgets('no overflow at 360dp and 1.5x text', (t) async {
    await seedWeekdayPlanWithToday('Chest & Back', exercises: 7, sets: 15);
    await pumpAtNarrowLargeText(t, TodayTab(onNavigate: (_, {segment}) {})); // helper
    expect(t.takeException(), isNull);
  });
}
```
Add helpers to `test/overhaul_test_support.dart`: `seedProfileName(String)` (writes the profile name setting the profile service reads — grep `profile_setup_service.dart` for the name key; if none exists, the greeting falls back to "Hi there" and the test seeds via the same key the onboarding writes in Task 15 — add the key `'profile_name'` there and here), `seedWeekdayPlanWithToday(name, {exercises, sets})` (inserts a WEEKDAY routine whose day tag matches `DateTime.now()` weekday, sets it active), `seedWeekdayPlanWithRestToday()`, `pumpAtNarrowLargeText(t, w)` (360x800, `TextScaler.linear(1.5)`), and import `PvCapsuleBars` from `package:lockout/widgets/pv/pv.dart`.

- [ ] **Step 2: Run to fail** — `C:\src\flutter\bin\flutter.bat test --concurrency=1 test/pv_today_test.dart` → FAIL.
- [ ] **Step 3: Implement** `PvCapsuleBars` (column per bar: rounded track of `barWidth` x `height`, fill from bottom by `fraction`, optional top dot `c.track`/white on highlight, label below in `labelSmall`; `Semantics(label: semanticLabel)` on the whole and `ExcludeSemantics` inside) and rebuild the pre-session Today composition above. Remove imports of pre-rebuild widgets from the pre-session path.
- [ ] **Step 4: Run** `C:\src\flutter\bin\flutter.bat test --concurrency=1 test/pv_today_test.dart test/today_tab_test.dart test/today_pre_session_test.dart test/home_composition_test.dart` → PASS (update old finders, never weaken behaviour assertions).
- [ ] **Step 5: Device check** light/dark + 360dp/1.5x; save to `.spine/qa/pv-today-*.png`; compare with `Main.dc.html` and `TodayDark.dc.html`.
- [ ] **Step 6: Commit** `git commit -m "feat(today): rebuild today in soft periwinkle"`

---

### Task 5: Plan draft model and transactional repository

**Files:**
- Create: `lib/services/plan_draft.dart`, `lib/services/plan_repository.dart`
- Test: `test/plan_draft_test.dart`, `test/plan_repository_test.dart`

**Interfaces:**
- Consumes: `DatabaseService.instance` (`database` getter, `getRoutines`, `getDaysForRoutine`, `getExercisesForDay`, `getActiveRoutine`, `setActiveRoutine`), `ExerciseLibrary.findByName`, `RoutineTemplate.all`, models from `lib/models/models.dart`.
- Produces:
```dart
const List<String> kWeekTags = ['SAT', 'SUN', 'MON', 'TUE', 'WED', 'THU', 'FRI'];

@immutable
class DraftExercise {
  const DraftExercise({this.id, required this.name, required this.sets,
      required this.repsMin, required this.repsMax, this.muscleGroup = '',
      this.restS = 60, this.note = '', this.weightKg = 0, this.videoUrl = ''});
  final String? id; // null = new
  final String name, muscleGroup, note, videoUrl;
  final int sets, repsMin, repsMax, restS; final double weightKg;
  DraftExercise copyWith({int? sets, int? repsMin, int? repsMax});
}

@immutable
class DraftDay {
  const DraftDay({this.id, required this.tag, required this.name, this.focus = '',
      this.exercises = const []});
  final String? id; final String tag, name, focus; final List<DraftExercise> exercises;
  DraftDay copyWith({String? name, List<DraftExercise>? exercises});
}

@immutable
class PlanDraft {
  const PlanDraft({this.routineId, this.name = '', this.mode = SchedulingMode.weekday,
      this.days = const []});
  final String? routineId; final String name; final SchedulingMode mode;
  final List<DraftDay> days; // weekday mode: kept in kWeekTags order

  bool get isValid; // name.trim() non-empty && days non-empty
  PlanDraft rename(String name);
  PlanDraft toggleWeekday(String tag);           // adds DraftDay(tag, name: '') or removes it
  PlanDraft addRotatingDay();                    // mode rotating: tag 'D1','D2',...
  PlanDraft renameDay(int dayIndex, String name);
  PlanDraft addExercises(int dayIndex, List<PickedExercise> picked);
  PlanDraft removeExercise(int dayIndex, int exerciseIndex);
  PlanDraft moveExercise(int dayIndex, int from, int to);
  PlanDraft setSets(int dayIndex, int exerciseIndex, int sets);
  PlanDraft applyTemplate(RoutineTemplate template); // replaces days; keeps name if set
  int get totalSets;
}

class PlanRepository {
  PlanRepository({DatabaseService? db});
  Future<PlanDraft> load(String routineId);
  /// Writes the whole draft in ONE transaction and returns the routine id.
  /// New routine: inserts routine, days, exercises; becomes active if it is
  /// the first routine. Existing routine: updates name/mode, upserts kept days
  /// and exercises by id (preserving ids so history keeps matching), deletes
  /// removed days AND their warm-ups, finishers and exercises explicitly
  /// (foreign-key cascades are not enabled), and leaves warm-ups/finishers of
  /// kept days untouched.
  Future<String> save(PlanDraft draft);
}
```

- [ ] **Step 1: Write the failing tests**

`test/plan_draft_test.dart`:
```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/data/routine_templates.dart';
import 'package:lockout/services/plan_draft.dart';
import 'package:lockout/widgets/house/nv_exercise_picker.dart';

const _bench = PickedExercise(name: 'Barbell Bench Press', muscleGroup: 'Chest',
    sets: 4, repsMin: 6, repsMax: 10);
const _row = PickedExercise(name: 'T-Bar Row', muscleGroup: 'Back',
    sets: 3, repsMin: 8, repsMax: 12);

void main() {
  test('weekday toggles keep Saturday-first order', () {
    var d = const PlanDraft(name: 'P');
    d = d.toggleWeekday('MON').toggleWeekday('SAT').toggleWeekday('THU');
    expect(d.days.map((x) => x.tag), ['SAT', 'MON', 'THU']);
    d = d.toggleWeekday('MON');
    expect(d.days.map((x) => x.tag), ['SAT', 'THU']);
  });

  test('exercises add, reorder, remove and clamp sets', () {
    var d = const PlanDraft(name: 'P').toggleWeekday('SUN');
    d = d.addExercises(0, [_bench, _row]);
    expect(d.days[0].exercises.map((e) => e.name), ['Barbell Bench Press', 'T-Bar Row']);
    d = d.moveExercise(0, 1, 0);
    expect(d.days[0].exercises.first.name, 'T-Bar Row');
    d = d.setSets(0, 0, 0);
    expect(d.days[0].exercises.first.sets, 1);
    d = d.setSets(0, 0, 99);
    expect(d.days[0].exercises.first.sets, 20);
    d = d.removeExercise(0, 0);
    expect(d.days[0].exercises.single.name, 'Barbell Bench Press');
    expect(d.totalSets, 4);
  });

  test('validity needs a name and a day', () {
    expect(const PlanDraft().isValid, isFalse);
    expect(const PlanDraft(name: ' ').toggleWeekday('SUN').isValid, isFalse);
    expect(const PlanDraft(name: 'P').isValid, isFalse);
    expect(const PlanDraft(name: 'P').toggleWeekday('SUN').isValid, isTrue);
  });

  test('applying the PPL template fills days and keeps the typed name', () {
    final ppl = RoutineTemplate.all.firstWhere((t) => t.key == 'ppl');
    final d = const PlanDraft(name: 'Mine').applyTemplate(ppl);
    expect(d.name, 'Mine');
    expect(d.days.map((x) => x.tag), ['SAT', 'SUN', 'MON']);
    expect(d.days.first.exercises, isNotEmpty);
  });

  test('rotating days are numbered', () {
    final d = const PlanDraft(name: 'R', mode: SchedulingMode.rotating)
        .addRotatingDay().addRotatingDay();
    expect(d.days.map((x) => x.tag), ['D1', 'D2']);
  });
}
```
(Import `SchedulingMode` from `package:lockout/models/models.dart`.)

`test/plan_repository_test.dart`:
```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/services/database_service.dart';
import 'package:lockout/services/plan_draft.dart';
import 'package:lockout/services/plan_repository.dart';
import 'package:lockout/widgets/house/nv_exercise_picker.dart';
import 'overhaul_test_support.dart';

const _bench = PickedExercise(name: 'Barbell Bench Press', muscleGroup: 'Chest',
    sets: 4, repsMin: 6, repsMax: 10);
const _row = PickedExercise(name: 'T-Bar Row', muscleGroup: 'Back',
    sets: 3, repsMin: 8, repsMax: 12);

void main() {
  useTestDatabase();
  final db = DatabaseService.instance;

  Future<void> clearRoutines() async {
    final d = await db.database;
    for (final t in ['exercises', 'warmups', 'finishers', 'training_days', 'routines']) {
      await d.delete(t);
    }
    await db.saveSetting('active_routine_id', '');
  }

  test('saving a new draft writes everything and activates the first plan', () async {
    await clearRoutines();
    final draft = const PlanDraft(name: 'Five day')
        .toggleWeekday('SUN').renameDay(0, 'Chest & Back').addExercises(0, [_bench, _row]);
    final id = await PlanRepository().save(draft);
    final days = await db.getDaysForRoutine(id);
    expect(days.single['name'], 'Chest & Back');
    final ex = await db.getExercisesForDay(days.single['id'] as String);
    expect(ex.map((e) => e['name']), ['Barbell Bench Press', 'T-Bar Row']);
    expect(ex.map((e) => e['order_index']), [0, 1]);
    expect((await db.getActiveRoutine())!['id'], id);
  });

  test('load then save round-trips and preserves ids', () async {
    await clearRoutines();
    final id = await PlanRepository().save(const PlanDraft(name: 'P')
        .toggleWeekday('SUN').addExercises(0, [_bench, _row]));
    final loaded = await PlanRepository().load(id);
    final dayId = loaded.days.single.id;
    final benchId = loaded.days.single.exercises.first.id;
    await PlanRepository().save(loaded.setSets(0, 0, 5).rename('P2'));
    final again = await PlanRepository().load(id);
    expect(again.name, 'P2');
    expect(again.days.single.id, dayId);
    expect(again.days.single.exercises.first.id, benchId);
    expect(again.days.single.exercises.first.sets, 5);
  });

  test('removing a day deletes its children explicitly', () async {
    await clearRoutines();
    final id = await PlanRepository().save(const PlanDraft(name: 'P')
        .toggleWeekday('SUN').toggleWeekday('MON').addExercises(1, [_row]));
    final loaded = await PlanRepository().load(id);
    final monId = loaded.days[1].id!;
    await db.insertWarmup({'id': 'w1', 'day_id': monId, 'name': 'Walk', 'amt': '4 min', 'order_index': 0});
    await PlanRepository().save(loaded.toggleWeekday('MON'));
    expect(await db.getExercisesForDay(monId), isEmpty);
    expect(await db.getWarmupsForDay(monId), isEmpty);
    expect((await db.getDaysForRoutine(id)).length, 1);
  });

  test('a failure mid-save leaves the database unchanged', () async {
    await clearRoutines();
    final repo = PlanRepository(db: db)..debugFailAfterDays = true; // test hook
    await expectLater(repo.save(const PlanDraft(name: 'P')
        .toggleWeekday('SUN').addExercises(0, [_bench])), throwsStateError);
    expect(await db.getRoutines(), isEmpty);
  });

  test('saving a second plan does not steal active status', () async {
    await clearRoutines();
    final first = await PlanRepository().save(const PlanDraft(name: 'A').toggleWeekday('SUN'));
    await PlanRepository().save(const PlanDraft(name: 'B').toggleWeekday('MON'));
    expect((await db.getActiveRoutine())!['id'], first);
  });
}
```
Add to `PlanRepository`: `@visibleForTesting bool debugFailAfterDays = false;` which throws `StateError('test failure')` inside the transaction after days are written.

- [ ] **Step 2: Run to fail** — `C:\src\flutter\bin\flutter.bat test --concurrency=1 test/plan_draft_test.dart test/plan_repository_test.dart` → FAIL.

- [ ] **Step 3: Implement `plan_draft.dart`**

Key logic (complete the obvious `copyWith`s):
```dart
PlanDraft toggleWeekday(String tag) {
  assert(kWeekTags.contains(tag));
  final exists = days.any((d) => d.tag == tag);
  final next = exists
      ? days.where((d) => d.tag != tag).toList()
      : [...days, DraftDay(tag: tag, name: '')];
  next.sort((a, b) => kWeekTags.indexOf(a.tag).compareTo(kWeekTags.indexOf(b.tag)));
  return _with(days: next);
}

PlanDraft addRotatingDay() =>
    _with(days: [...days, DraftDay(tag: 'D${days.length + 1}', name: '')]);

PlanDraft addExercises(int i, List<PickedExercise> picked) => _replaceDay(i,
    days[i].copyWith(exercises: [
      ...days[i].exercises,
      for (final p in picked)
        DraftExercise(name: p.name, sets: p.sets, repsMin: p.repsMin,
            repsMax: p.repsMax, muscleGroup: p.muscleGroup),
    ]));

PlanDraft setSets(int d, int e, int sets) {
  final list = [...days[d].exercises];
  list[e] = list[e].copyWith(sets: sets.clamp(1, 20));
  return _replaceDay(d, days[d].copyWith(exercises: list));
}

PlanDraft moveExercise(int d, int from, int to) {
  final list = [...days[d].exercises];
  final item = list.removeAt(from);
  list.insert(to.clamp(0, list.length), item);
  return _replaceDay(d, days[d].copyWith(exercises: list));
}

PlanDraft applyTemplate(RoutineTemplate t) => _with(
    name: name.trim().isEmpty ? t.name : name,
    mode: SchedulingMode.weekday,
    days: [
      for (final td in t.days)
        DraftDay(tag: td.tag, name: td.name, focus: td.focus, exercises: [
          for (final n in td.exercises)
            if (ExerciseLibrary.findByName(n) case final lib?)
              DraftExercise(name: lib.name, sets: lib.defaultSets,
                  repsMin: lib.defaultRepsMin, repsMax: lib.defaultRepsMax,
                  muscleGroup: lib.muscleGroup),
        ]),
    ]..sort((a, b) => kWeekTags.indexOf(a.tag).compareTo(kWeekTags.indexOf(b.tag))));
```
A day with an empty `name` is saved with a default name: its weekday ("Sunday") in weekday mode, "Day n" in rotating mode — compute this in `PlanRepository.save`, not in the draft.

- [ ] **Step 4: Implement `plan_repository.dart`**

```dart
Future<String> save(PlanDraft draft) async {
  if (!draft.isValid) throw ArgumentError('Plan needs a name and at least one day');
  final d = await _db.database;
  final now = DateTime.now();
  final routineId = draft.routineId ?? now.microsecondsSinceEpoch.toString();
  final hadRoutines = (await _db.getRoutines()).isNotEmpty;
  var seq = 0;
  String newId(String prefix) => '$routineId-$prefix${now.microsecondsSinceEpoch}-${seq++}';

  await d.transaction((txn) async {
    final existing = await txn.query('routines', where: 'id = ?', whereArgs: [routineId]);
    final routineRow = Routine(id: routineId, name: draft.name.trim(),
        schedulingMode: draft.mode,
        createdAt: existing.isEmpty ? now.toIso8601String()
            : existing.first['created_at'] as String).toMap();
    if (existing.isEmpty) {
      await txn.insert('routines', routineRow);
    } else {
      await txn.update('routines', {'name': routineRow['name'],
          'scheduling_mode': routineRow['scheduling_mode']},
          where: 'id = ?', whereArgs: [routineId]);
    }

    final oldDays = await txn.query('training_days',
        where: 'routine_id = ?', whereArgs: [routineId]);
    final keptDayIds = draft.days.map((x) => x.id).whereType<String>().toSet();
    for (final od in oldDays) {
      final id = od['id'] as String;
      if (keptDayIds.contains(id)) continue;
      for (final t in ['exercises', 'warmups', 'finishers']) {
        await txn.delete(t, where: 'day_id = ?', whereArgs: [id]);
      }
      await txn.delete('training_days', where: 'id = ?', whereArgs: [id]);
    }

    for (var i = 0; i < draft.days.length; i++) {
      final day = draft.days[i];
      final dayId = day.id ?? newId('d');
      final name = day.name.trim().isNotEmpty ? day.name.trim() : _defaultDayName(draft.mode, day.tag, i);
      final row = {'id': dayId, 'routine_id': routineId, 'name': name, 'tag': day.tag,
          'order_index': i, 'focus': day.focus};
      if (day.id == null) {
        await txn.insert('training_days', {...row, 'note': '', 'is_rest_day': 0});
      } else {
        await txn.update('training_days', row, where: 'id = ?', whereArgs: [dayId]);
      }
      if (debugFailAfterDays) throw StateError('test failure');

      final oldEx = await txn.query('exercises', where: 'day_id = ?', whereArgs: [dayId]);
      final keptEx = day.exercises.map((e) => e.id).whereType<String>().toSet();
      for (final oe in oldEx) {
        if (!keptEx.contains(oe['id'])) {
          await txn.delete('exercises', where: 'id = ?', whereArgs: [oe['id']]);
        }
      }
      for (var j = 0; j < day.exercises.length; j++) {
        final e = day.exercises[j];
        final exRow = {'day_id': dayId, 'name': e.name, 'target_sets': e.sets,
            'target_reps_min': e.repsMin, 'target_reps_max': e.repsMax,
            'target_weight_kg': e.weightKg, 'rest_default_s': e.restS,
            'note': e.note, 'video_url': e.videoUrl, 'muscle_group': e.muscleGroup,
            'order_index': j};
        if (e.id == null) {
          await txn.insert('exercises', {'id': newId('e'), ...exRow});
        } else {
          await txn.update('exercises', exRow, where: 'id = ?', whereArgs: [e.id]);
        }
      }
    }
  });
  if (!hadRoutines) await _db.setActiveRoutine(routineId);
  return routineId;
}

static const _weekdayNames = {'SAT': 'Saturday', 'SUN': 'Sunday', 'MON': 'Monday',
    'TUE': 'Tuesday', 'WED': 'Wednesday', 'THU': 'Thursday', 'FRI': 'Friday'};
String _defaultDayName(SchedulingMode m, String tag, int i) =>
    m == SchedulingMode.weekday ? (_weekdayNames[tag] ?? 'Day ${i + 1}') : 'Day ${i + 1}';
```
`load(routineId)` reads the routine, its days (order_index) and each day's exercises (order_index) into a `PlanDraft` with ids filled. Check `ExerciseDef.toMap()` column names against the table before writing rows (the schema in `database_service.dart:155-170` is authoritative).

- [ ] **Step 5: Run** both test files → PASS. Also `test/backup_roundtrip_test.dart` → PASS.
- [ ] **Step 6: Commit** `git commit -m "feat(training): add plan draft and transactional plan save"`

---

### Task 6: One-screen plan builder

**Files:**
- Create: `lib/screens/plan_builder_screen.dart`
- Modify: `lib/screens/routines_tab.dart` — "New plan" and "Edit plan" open `PlanBuilderScreen`; delete `_CreateRoutineForm`, `_DayForm`, `_RenameRoutineForm` and their call sites (keep `_ExerciseForm` and `_SubItemForm` for per-exercise detail and warm-ups until Task 10)
- Test: `test/plan_builder_screen_test.dart`; update `test/routine_builder_test.dart`, `test/routines_tab_test.dart`

**Interfaces:**
- Consumes: `PlanDraft`, `PlanRepository` (Task 5), `showExercisesPicker` (returns `Future<List<PickedExercise>?>`), `PvExerciseCover` (Task 8 — until it lands use a 46dp `PvTile(tone: blue)` placeholder with the muscle-group initial, then swap in Task 8), `RoutineTemplate.all`.
- Produces: `class PlanBuilderScreen extends StatefulWidget { const PlanBuilderScreen({super.key, this.routineId, this.repository}); final String? routineId; final PlanRepository? repository; }` — pops with the saved routine id (`String`) or `null` when discarded.

Composition (match `Builder.dc.html` / `BuilderDark.dc.html`):
- Top row: close `PvIconCircle` (semantic "Close without saving"), title "New plan" / "Edit plan".
- `PvField(label: 'Plan name')`.
- "Start from" chips: "Blank" + every non-blank `RoutineTemplate` by name. Picking a template when days already have exercises asks "Replace your days with {template}?" (Replace / Keep mine).
- "Schedule" `PvSegmented`: "Weekdays" / "Any order". Weekdays shows "Training days · tap to add" and seven 42dp circle toggles Sat..Fri (`Semantics(toggled:)`, label "Saturday" etc.). Any order shows a "+ Add day" pill.
- One `PvCard` per day: tag chip ("Sun" / "D1"), inline editable day name (hint "Name this day", e.g. "Chest & Back"), collapse chevron. Expanded: exercise rows (cover 46dp, name, "{min}–{max} reps", `PvStepper` for sets, long-press drag handle via `ReorderableListView` with `buildDefaultDragHandles: false` and `ReorderableDragStartListener`; swipe or trailing menu "Remove"), then dashed "+ Add exercises" button opening `showExercisesPicker`. Collapsed: "{n} exercises · {sets} sets". The most recently added day starts expanded; the others start collapsed.
- Sticky bottom: `PvPillButton(label: 'Save plan · {n} days', expand: true)`, disabled with the hint "Add a name and at least one day" until `draft.isValid`.
- Back/close with changes → dialog "Discard this plan?" (Discard / Keep editing). Without changes → pop immediately.
- Saving shows progress on the button; on success pop with the id; on failure show snackbar "Plan not saved. Please try again." and keep the draft.

- [ ] **Step 1: Write the failing tests**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/screens/plan_builder_screen.dart';
import 'package:lockout/services/database_service.dart';
import 'overhaul_test_support.dart';
import 'test_helpers.dart';

void main() {
  useTestDatabase();

  Future<String?> openBuilder(WidgetTester t, {String? routineId}) async {
    String? result;
    await pumpPage(t, Builder(builder: (c) => TextButton(
        onPressed: () async => result = await Navigator.push<String>(c,
            MaterialPageRoute(builder: (_) => PlanBuilderScreen(routineId: routineId))),
        child: const Text('open'))));
    await t.tap(find.text('open'));
    await settle(t);
    return result;
  }

  testWidgets('save stays disabled until name and a day exist', (t) async {
    await openBuilder(t);
    final save = find.bySemanticsLabel(RegExp('^Save plan'));
    expect(t.widget<Semantics>(find.ancestor(of: save, matching: find.byType(Semantics)).first)
        .properties.enabled, isFalse);
    await t.enterText(find.byType(TextField).first, 'Five day');
    await t.tap(find.bySemanticsLabel('Sunday'));
    await settle(t);
    expect(find.bySemanticsLabel('Save plan · 1 day'), findsOneWidget);
  });

  testWidgets('building a plan in one screen saves days and exercises', (t) async {
    await openBuilder(t);
    await t.enterText(find.byType(TextField).first, 'Five day');
    await t.tap(find.bySemanticsLabel('Sunday'));
    await settle(t);
    await t.enterText(find.widgetWithText(TextField, 'Name this day'), 'Chest & Back');
    await t.tap(find.text('+ Add exercises'));
    await settle(t);
    await t.tap(find.text('Barbell Bench Press'));      // picker row
    await t.tap(find.textContaining(RegExp(r'^Add \d')));  // picker confirm button; match picker copy
    await settle(t);
    await t.tap(find.bySemanticsLabel('More sets'));
    await t.tap(find.bySemanticsLabel('Save plan · 1 day'));
    await settle(t);
    final routines = await DatabaseService.instance.getRoutines();
    final plan = routines.firstWhere((r) => r['name'] == 'Five day');
    final days = await DatabaseService.instance.getDaysForRoutine(plan['id'] as String);
    expect(days.single['name'], 'Chest & Back');
    final ex = await DatabaseService.instance.getExercisesForDay(days.single['id'] as String);
    expect(ex.single['name'], 'Barbell Bench Press');
    expect(ex.single['target_sets'], 5); // library default 4, +1
  });

  testWidgets('closing with changes asks before discarding and writes nothing', (t) async {
    final before = (await DatabaseService.instance.getRoutines()).length;
    await openBuilder(t);
    await t.enterText(find.byType(TextField).first, 'Temp');
    await t.tap(find.bySemanticsLabel('Close without saving'));
    await settle(t);
    expect(find.text('Discard this plan?'), findsOneWidget);
    await t.tap(find.text('Discard'));
    await settle(t);
    expect((await DatabaseService.instance.getRoutines()).length, before);
  });

  testWidgets('editing keeps exercise order and ids', (t) async {
    final id = await seedPlanWithTwoExercises(); // helper: returns routine id
    await openBuilder(t, routineId: id);
    expect(find.text('Edit plan'), findsOneWidget);
    await t.tap(find.bySemanticsLabel(RegExp('^Save plan')));
    await settle(t);
    final day = (await DatabaseService.instance.getDaysForRoutine(id)).single;
    final ex = await DatabaseService.instance.getExercisesForDay(day['id'] as String);
    expect(ex.map((e) => e['id']), ['seed-e0', 'seed-e1']);
  });

  testWidgets('no overflow at 360dp and 1.5x text', (t) async {
    await pumpAtNarrowLargeText(t, const PlanBuilderScreen());
    await t.tap(find.bySemanticsLabel('Sunday'));
    await settle(t);
    expect(t.takeException(), isNull);
  });
}
```
Read `nv_exercise_picker.dart` for the exact confirm-button copy and fix the finder in step 1 before running. Add `seedPlanWithTwoExercises()` to `overhaul_test_support.dart` (routine `seed`, one SUN day `seed-d0`, exercises `seed-e0`, `seed-e1`).

- [ ] **Step 2: Run to fail.**
- [ ] **Step 3: Implement** the screen as a `StatefulWidget` holding `PlanDraft _draft` and `PlanDraft _initial`; every edit is `setState(() => _draft = _draft.x(...))`; dirty = `_draft != _initial` (implement `==`/`hashCode` on the draft classes with `Object.hash`/`Object.hashAll`, and add a draft-equality test to `plan_draft_test.dart`). Wire Training's "New plan" (top-right ink pill) and "Edit plan" to `Navigator.push(... PlanBuilderScreen(routineId: ...))` and `reload()` on return.
- [ ] **Step 4: Run** `test/plan_builder_screen_test.dart test/plan_draft_test.dart test/routine_builder_test.dart test/routines_tab_test.dart` → PASS.
- [ ] **Step 5: Device check** building the user's 5-day plan from scratch on the emulator (light + dark + 360dp/1.5x). Save screenshots `.spine/qa/pv-builder-*.png`.
- [ ] **Step 6: Commit** `git commit -m "feat(training): build a whole plan on one screen"`

---

### Task 7: Exercise media data and bundled drawings

**Files:**
- Create: `tool/fetch_everkinetic.py` (build-time helper, not shipped), `lib/data/exercise_media.dart`, `assets/exercises/` (PNG pairs), `assets/exercises/LICENSE-everkinetic.txt`, `assets/exercises/CREDITS.md`
- Modify: `pubspec.yaml` (`assets:` adds `assets/exercises/`)
- Test: `test/exercise_media_test.dart`

**Interfaces:**
- Produces:
```dart
enum MuscleRegion { chest, obliques, abs, biceps, triceps, neck, frontDeltoids,
  forearm, abductors, adductors, quadriceps, calves, knees, trapezius, upperBack,
  lowerBack, backDeltoids, gluteal, hamstring }

@immutable
class ExerciseMediaInfo {
  const ExerciseMediaInfo({this.startAsset, this.endAsset, required this.primary,
      this.secondary = const {}, this.steps = const []});
  final String? startAsset, endAsset;       // null when no drawing
  final Set<MuscleRegion> primary, secondary;
  final List<String> steps;
  bool get hasDrawing => startAsset != null && endAsset != null;
  bool get showsBack;                        // true when primary is mostly posterior
}

class ExerciseMedia {
  static ExerciseMediaInfo forName(String exerciseName);
  static const Map<String, String> everkineticIdByName; // catalog name → 4-digit id
}
```

Mapping table (catalog name → Everkinetic id), exactly:
```dart
static const Map<String, String> everkineticIdByName = {
  'Barbell Bench Press': '0042', 'Incline Barbell Bench Press': '0043',
  'Decline Barbell Bench Press': '0051', 'Dumbbell Bench Press': '0055',
  'Incline Dumbbell Press': '0080', 'Dumbbell Fly': '0056', 'Incline Dumbbell Fly': '0062',
  'Cable Crossover': '0048', 'Low Cable Fly': '0060', 'Pec Deck Machine': '0047',
  'Chest Press Machine': '0066', 'Push-Up': '0077', 'Decline Push-Up': '0075',
  'Diamond Push-Up': '0188', 'Chest Dip': '0054', 'Deadlift': '0099',
  'Barbell Row': '0298', 'T-Bar Row': '0029', 'Lat Pulldown': '0097',
  'Close-Grip Lat Pulldown': '0096', 'Straight-Arm Pulldown': '0092',
  'Seated Cable Row': '0025', 'Pull-Up': '0087', 'Chin-Up': '0089',
  'Neutral-Grip Pull-Up': '0090', 'Inverted Row': '0086', 'Back Extension': '0103',
  'Good Morning': '0101', 'Barbell Shrug': '0030', 'Dumbbell Shrug': '0005',
  'Overhead Press': '0004', 'Seated Dumbbell Shoulder Press': '0012',
  'Arnold Press': '0006', 'Dumbbell Shoulder Press': '0012',
  'Single-Arm Dumbbell Shoulder Press': '0038', 'Lateral Raise': '0018',
  'Front Raise': '0010', 'Rear Delt Fly': '0032', 'Upright Row': '0016',
  'Shoulder Press Machine': '0003', 'Barbell Curl': '0211', 'EZ-Bar Curl': '0226',
  'Dumbbell Curl': '0224', 'Alternating Dumbbell Curl': '0223', 'Hammer Curl': '0227',
  'Incline Dumbbell Curl': '0230', 'Preacher Curl': '0239', 'Concentration Curl': '0220',
  'Cable Curl': '0212', 'Spider Curl': '0245', 'Close-Grip Bench Press': '0049',
  'Triceps Pushdown': '0205', 'Rope Triceps Pushdown': '0206', 'Skull Crusher': '0183',
  'Dumbbell Overhead Extension': '0192', 'Triceps Kickback': '0204',
  'Triceps Dip': '0172', 'Bench Dip': '0162', 'Back Squat': '0122',
  'Front Squat': '0138', 'Leg Press': '0127', 'Hack Squat': '0123',
  'Walking Lunge': '0121', 'Reverse Lunge': '0129', 'Step-Up': '0137',
  'Leg Extension': '0142', 'Seated Leg Extension': '0142', 'Lying Leg Curl': '0117',
  'Seated Leg Curl': '0119', 'Romanian Deadlift': '0118', 'Glute Bridge': '0109',
  'Cable Kickback': '0112', 'Hip Abduction Machine': '0156',
  'Standing Calf Raise': '0281', 'Seated Calf Raise': '0279',
  'Dumbbell Calf Raise': '0283', 'Side Plank': '0113', 'Crunch': '0291',
  'Bicycle Crunch': '0289', 'Cable Crunch': '0288', 'Ab Wheel Rollout': '0285',
  'Lying Leg Raise': '0021', 'Superman': '0105', 'Reverse Curl': '0257',
  'Ankle Circles': '0270',
};
```
Before relying on any pairing, open both PNGs for each id (`docs/design/soft-periwinkle-preview/everkinetic-exercises.json` lists titles) and drop any pair whose drawing clearly shows a different movement; record drops in `CREDITS.md`.

Everkinetic muscle name → region translation (used by the fetch script to emit Dart):
`pectoralis major→chest`, `deltoid→frontDeltoids`, `deltoideus (clavicula)→frontDeltoids`, `triceps brachii→triceps`, `biceps brachii→biceps`, `forearm→forearm`, `latissimus dorsi→upperBack`, `trapezius→trapezius`, `upper back→upperBack`, `back→upperBack`, `erector spinae→lowerBack`, `quadriceps→quadriceps`, `ischiocrural muscles→hamstring`, `glutaeus maximus→gluteal`, `gastrocnemius→calves`, `soleus→calves`, `abdominals→abs`, `obliques→obliques`, `hip abductors→abductors`, `core→abs`. Exercises whose name contains "Rear Delt" or "Reverse Pec Deck" or "Face Pull" use `backDeltoids` instead of `frontDeltoids`.

Fallback for names not in the table (catalog `muscleGroup` via `ExerciseLibrary.groupFor`, or custom ''):
`Chest→{chest}`, `Back→{upperBack}`, `Shoulders→{frontDeltoids}`, `Biceps→{biceps}`, `Triceps→{triceps}`, `Legs→{quadriceps, hamstring}`, `Glutes→{gluteal}`, `Calves→{calves}`, `Core→{abs, obliques}`, `Forearms→{forearm}`, `Cardio`/`Full Body`/`Mobility`/'' → `{}`. Also hand-set: `Face Pull→{backDeltoids}/{trapezius}`, `Reverse Pec Deck→{backDeltoids}`, `Cable Lateral Raise→{frontDeltoids}`, `Dead Bug→{abs}`, `Pallof Press→{obliques, abs}`, `Plank→{abs}`, `Wrist Curl→{forearm}`, `Reverse Wrist Curl→{forearm}`, `Overhead Cable Extension→{triceps}`.

`showsBack` = primary contains any of `{upperBack, lowerBack, trapezius, backDeltoids, gluteal, hamstring}` and none of `{chest, abs, quadriceps, biceps}`.

- [ ] **Step 1: Write the fetch tool** `tool/fetch_everkinetic.py` (run once with `python -I tool/fetch_everkinetic.py`): reads the mapping (keep a copy of the table at the top of the script), downloads `https://raw.githubusercontent.com/everkinetic/data/master/dist/png/<id>-relaxation.png` and `-tension.png` to `assets/exercises/<id>-start.png` / `<id>-end.png`, re-saves each with Pillow if installed (`Image.open(p).convert('L').quantize(16).save(p, optimize=True)`; otherwise copies as-is), downloads `dist/exercises.json` steps and muscle lists, and writes `lib/data/exercise_media_generated.dart` containing `const Map<String, (List<String> primary, List<String> secondary, List<String> steps)> kEverkineticData = {...}` keyed by id, with region names already translated. Downloads the repo's `LICENSE.md` to `assets/exercises/LICENSE-everkinetic.txt`. Print total asset bytes; target under 8 MB.

- [ ] **Step 2: Write the failing test**
```dart
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/data/exercise_library.dart';
import 'package:lockout/data/exercise_media.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('mapped exercise has both drawings and chest as primary', () {
    final m = ExerciseMedia.forName('Incline Dumbbell Press');
    expect(m.hasDrawing, isTrue);
    expect(m.startAsset, 'assets/exercises/0080-start.png');
    expect(m.primary, contains(MuscleRegion.chest));
    expect(m.steps, isNotEmpty);
  });

  test('lookup ignores case and surrounding spaces', () {
    expect(ExerciseMedia.forName('  incline dumbbell press ').hasDrawing, isTrue);
  });

  test('unmapped catalog exercise falls back to its muscle group', () {
    final m = ExerciseMedia.forName('Dead Bug');
    expect(m.hasDrawing, isFalse);
    expect(m.primary, {MuscleRegion.abs});
  });

  test('custom exercise has no drawing and no highlight', () {
    final m = ExerciseMedia.forName('Hamstring Exercise (Ask Physio)');
    expect(m.hasDrawing, isFalse);
    expect(m.primary, isEmpty);
  });

  test('back exercises choose the back view', () {
    expect(ExerciseMedia.forName('T-Bar Row').showsBack, isTrue);
    expect(ExerciseMedia.forName('Barbell Bench Press').showsBack, isFalse);
  });

  test('every mapped name exists in the catalog', () {
    for (final n in ExerciseMedia.everkineticIdByName.keys) {
      expect(ExerciseLibrary.findByName(n), isNotNull, reason: n);
    }
  });

  test('every mapped asset is bundled', () async {
    for (final id in ExerciseMedia.everkineticIdByName.values.toSet()) {
      for (final pose in ['start', 'end']) {
        final data = await rootBundle.load('assets/exercises/$id-$pose.png');
        expect(data.lengthInBytes, greaterThan(1000), reason: '$id-$pose');
      }
    }
  });

  test('licence ships with the drawings', () async {
    final text = await rootBundle.loadString('assets/exercises/LICENSE-everkinetic.txt');
    expect(text, contains('Attribution-ShareAlike'));
  });
}
```
- [ ] **Step 3: Run to fail.**
- [ ] **Step 4: Run the fetch tool, implement `exercise_media.dart`** (normalises with `name.trim().toLowerCase()`, builds a lower-cased index of the table once, merges generated data with the hand-set overrides above, overrides win), add `- assets/exercises/` to `pubspec.yaml` `flutter: assets:` (keep the existing branding asset line).
- [ ] **Step 5: Run** `test/exercise_media_test.dart` → PASS.
- [ ] **Step 6: Commit** `git add tool assets/exercises lib/data pubspec.yaml test/exercise_media_test.dart && git commit -m "feat(exercises): bundle everkinetic drawings and muscle data"`

---

### Task 8: Line-art muscle map and exercise cover

**Files:**
- Create: `lib/data/muscle_polygons.dart`, `assets/licenses/LICENSE-react-body-highlighter.txt`, `lib/widgets/pv/pv_muscle_map.dart`, `lib/widgets/pv/pv_exercise_cover.dart`
- Modify: `lib/screens/plan_builder_screen.dart` (swap the placeholder thumbnail for `PvExerciseCover`)
- Test: `test/pv_muscle_map_test.dart`

**Interfaces:**
- Consumes: `MuscleRegion`, `ExerciseMedia.forName` (Task 7).
- Produces:
```dart
class MusclePolygons {
  static const Size viewBox = Size(1000, 1955);
  static const Map<MuscleRegion, List<List<double>>> front; // flat x,y lists
  static const Map<MuscleRegion, List<List<double>>> back;
}
enum MuscleView { front, back }
class PvMuscleMap extends StatelessWidget {
  const PvMuscleMap({super.key, required this.primary, this.secondary = const {},
      this.view = MuscleView.front, this.width = 76, required this.semanticLabel});
}
class PvExerciseCover extends StatelessWidget {
  const PvExerciseCover({super.key, required this.exerciseName, this.size = 72,
      this.radius = 20, this.showPlay = false, this.toneIndex = 0});
}
```

- Polygon data: convert `docs/design/soft-periwinkle-preview/react-body-highlighter-assets-index.ts` (`anteriorData` → `front`, `posteriorData` → `back`) into Dart with a one-off script (`python -I` reading the .ts, regex `MuscleType\.(\w+)` + `'([^']+)'`). Map their names: CHEST→chest, OBLIQUES→obliques, ABS→abs, BICEPS→biceps, TRICEPS→triceps, NECK→neck, FRONT_DELTOIDS→frontDeltoids, HEAD→(drawn as neutral, key it under neck? no — add a private `_head` list drawn neutral), ABDUCTORS→abductors, ADDUCTOR→adductors, QUADRICEPS→quadriceps, KNEES→knees, CALVES→calves, FOREARM→forearm, TRAPEZIUS→trapezius, UPPER_BACK→upperBack, LOWER_BACK→lowerBack, BACK_DELTOIDS→backDeltoids, GLUTEAL→gluteal, HAMSTRING→hamstring, LEFT_SOLEUS/RIGHT_SOLEUS→calves. Put the head polygons in `static const List<List<double>> frontHead, backHead`. Copy the upstream MIT licence text (`gh api repos/giavinh79/react-body-highlighter/license --jq .content | base64 -d`) to `assets/licenses/LICENSE-react-body-highlighter.txt` and add `- assets/licenses/` to pubspec assets.
- Painter (match `Player.dc.html`): scale `viewBox` to fit; every polygon filled `c.track`-like pale (`LockoutColors.of(context).primarySoft` blended toward card: use `Color.lerp(c.card, c.primarySoft, .5)`), stroked `c.muted` at `7 * scale` px... use stroke width `max(1.0, 7 * scale)`, `StrokeJoin.round`; primary regions fill `c.warm` with stroke `Color.lerp(c.warm, c.ink, .35)`; secondary fill `Color.lerp(c.warm, c.card, .55)`. `Semantics(image: true, label: semanticLabel)`.
- Cover: `ClipRRect(radius)` of a `DecoratedBox(color: [c.tileBlue, c.tileLilac, c.tileYellow, c.tilePeach][toneIndex % 4])` — in dark theme use `LockoutColors.light` tile colours so black line art stays legible. If `hasDrawing`: `Image.asset(startAsset, fit: BoxFit.contain, colorBlendMode: BlendMode.multiply, color: tile)`; else a centred `PvMuscleMap(primary:, secondary:, view: showsBack ? back : front, width: size * .45)`. `showPlay` adds a 24dp ink circle with a play glyph bottom-right. `ExcludeSemantics` (the row carries the label).

- [ ] **Step 1: Write the failing test**
```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/data/exercise_media.dart';
import 'package:lockout/data/muscle_polygons.dart';
import 'package:lockout/theme/lockout_theme.dart';
import 'package:lockout/widgets/pv/pv.dart';

Widget host(Widget w, {Brightness b = Brightness.light}) =>
    MaterialApp(theme: LockoutTheme.build(b), home: Scaffold(body: Center(child: w)));

void main() {
  test('front and back polygons cover the regions the app highlights', () {
    for (final r in [MuscleRegion.chest, MuscleRegion.abs, MuscleRegion.biceps,
        MuscleRegion.triceps, MuscleRegion.frontDeltoids, MuscleRegion.quadriceps,
        MuscleRegion.calves, MuscleRegion.forearm, MuscleRegion.obliques]) {
      expect(MusclePolygons.front[r], isNotNull, reason: '$r front');
    }
    for (final r in [MuscleRegion.upperBack, MuscleRegion.lowerBack, MuscleRegion.trapezius,
        MuscleRegion.backDeltoids, MuscleRegion.gluteal, MuscleRegion.hamstring,
        MuscleRegion.calves, MuscleRegion.triceps]) {
      expect(MusclePolygons.back[r], isNotNull, reason: '$r back');
    }
    for (final p in MusclePolygons.front.values.expand((x) => x)) {
      expect(p.length.isEven && p.length >= 6, isTrue);
    }
  });

  testWidgets('muscle map exposes its label', (t) async {
    await t.pumpWidget(host(const PvMuscleMap(primary: {MuscleRegion.chest},
        semanticLabel: 'Chest highlighted')));
    expect(find.bySemanticsLabel('Chest highlighted'), findsOneWidget);
  });

  testWidgets('cover shows the drawing for a mapped exercise', (t) async {
    await t.pumpWidget(host(const PvExerciseCover(exerciseName: 'Incline Dumbbell Press')));
    final img = t.widget<Image>(find.byType(Image));
    expect((img.image as AssetImage).assetName, 'assets/exercises/0080-start.png');
  });

  testWidgets('cover falls back to the muscle map', (t) async {
    await t.pumpWidget(host(const PvExerciseCover(exerciseName: 'Dead Bug')));
    expect(find.byType(Image), findsNothing);
    expect(find.byType(PvMuscleMap), findsOneWidget);
  });

  testWidgets('dark theme keeps a light cover tile', (t) async {
    await t.pumpWidget(host(const PvExerciseCover(exerciseName: 'T-Bar Row'),
        b: Brightness.dark));
    final box = t.widget<DecoratedBox>(find.descendant(
        of: find.byType(PvExerciseCover), matching: find.byType(DecoratedBox)).first);
    expect(((box.decoration as BoxDecoration).color!).computeLuminance(), greaterThan(0.5));
  });
}
```
- [ ] **Step 2: Run to fail.**
- [ ] **Step 3: Implement** polygons (generated), painter, cover; swap the builder thumbnail.
- [ ] **Step 4: Run** `test/pv_muscle_map_test.dart test/plan_builder_screen_test.dart` → PASS.
- [ ] **Step 5: Commit** `git commit -m "feat(exercises): add line-art muscle map and exercise covers"`

---

### Task 9: In-app exercise player

**Files:**
- Create: `lib/screens/exercise_player_screen.dart`
- Modify: `lib/screens/routines_tab.dart:128-135` and `lib/screens/today_tab.dart:844-851` (`_openVideo` pushes `ExercisePlayerScreen` instead of `ExerciseVideoScreen`), `lib/screens/about_screen.dart` (credits)
- Keep: `lib/screens/exercise_video_screen.dart` — the player's YouTube button still uses its URL logic; extract `static Uri youtubeSearchUri(String name, {String videoUrl = ''})` into `lib/services/exercise_video_url.dart` if it is not already a standalone function (grep `exercise_video_url_test.dart` for the existing seam and reuse it).
- Test: `test/exercise_player_screen_test.dart`; update `test/exercise_video_screen_test.dart` only if the extraction changes imports

**Interfaces:**
- Consumes: `ExerciseMedia.forName`, `PvMuscleMap`, `PvExerciseCover`, existing YouTube URL builder, `externalLauncher` seam pattern from `ExerciseVideoScreen`.
- Produces: `class ExercisePlayerScreen extends StatefulWidget { const ExercisePlayerScreen({super.key, required this.exerciseName, this.sets, this.repsMin, this.repsMax, this.restS, this.videoUrl = '', this.externalLauncher}); }`

Composition (match `Player.dc.html`): back circle + "{group} · {equipment}" caption; 300dp lilac media card with white radial glow; drawing alternates start/end every 1100ms (`Timer.periodic`, cancelled in `dispose`), title + play/pause circle (semantics "Pause"/"Play"), two progress segments + "Start pose"/"End pose"; reduced motion: no timer, both poses side by side, no play button. No drawing: the media card shows a large `PvMuscleMap` instead. Muscle card: map (front or back per `showsBack`) + "Main muscle" / "Also works" with dot legends + "{sets} sets × {min}–{max} · rest {s}s" (omit pieces that are null). Steps card (numbered, from `steps`; hidden if empty). Outline pill "Watch a real video on YouTube" → `externalLauncher ?? launchUrl(mode: externalApplication)`; on failure snackbar "Couldn't open YouTube." Credit line "Illustrations: Everkinetic, CC BY-SA 4.0 · Muscle map: react-body-highlighter, MIT" (only the parts that apply). Region display names: chest→"Chest", frontDeltoids→"Front delts", backDeltoids→"Rear delts", upperBack→"Upper back", lowerBack→"Lower back", gluteal→"Glutes", hamstring→"Hamstrings", quadriceps→"Quads", others capitalised.

- [ ] **Step 1: Write the failing test**
```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/screens/exercise_player_screen.dart';
import 'overhaul_test_support.dart';

void main() {
  testWidgets('loops between poses and pauses', (t) async {
    await pumpPage(t, const ExercisePlayerScreen(exerciseName: 'Incline Dumbbell Press'));
    String asset() => ((t.widget<Image>(find.byKey(const Key('player-pose'))).image)
        as AssetImage).assetName;
    expect(asset(), endsWith('0080-start.png'));
    await t.pump(const Duration(milliseconds: 1150));
    expect(asset(), endsWith('0080-end.png'));
    await t.tap(find.bySemanticsLabel('Pause'));
    await t.pump(const Duration(milliseconds: 2500));
    expect(asset(), endsWith('0080-end.png'));
    expect(find.bySemanticsLabel('Play'), findsOneWidget);
  });

  testWidgets('reduced motion shows both poses and no timer', (t) async {
    await pumpPage(t, const MediaQuery(data: MediaQueryData(disableAnimations: true),
        child: ExercisePlayerScreen(exerciseName: 'Incline Dumbbell Press')));
    expect(find.byType(Image), findsNWidgets(2));
    expect(find.bySemanticsLabel('Pause'), findsNothing);
  });

  testWidgets('shows muscles, targets and steps', (t) async {
    await pumpPage(t, const ExercisePlayerScreen(exerciseName: 'Incline Dumbbell Press',
        sets: 2, repsMin: 8, repsMax: 12, restS: 120));
    expect(find.text('Chest'), findsOneWidget);
    expect(find.text('2 sets × 8–12 · rest 120s'), findsOneWidget);
    expect(find.text('1'), findsWidgets);
  });

  testWidgets('YouTube opens only on tap, through the launcher', (t) async {
    final opened = <Uri>[];
    await pumpPage(t, ExercisePlayerScreen(exerciseName: 'Leg Press',
        externalLauncher: (u) async { opened.add(u); return true; }));
    expect(opened, isEmpty);
    await t.tap(find.text('Watch a real video on YouTube'));
    await t.pump();
    expect(opened.single.host, 'www.youtube.com');
  });

  testWidgets('custom exercise without drawing shows a muscle map card', (t) async {
    await pumpPage(t, const ExercisePlayerScreen(exerciseName: 'My own move'));
    expect(find.byKey(const Key('player-pose')), findsNothing);
    expect(t.takeException(), isNull);
  });
}
```
- [ ] **Step 2: Run to fail.**
- [ ] **Step 3: Implement**; key the pose `Image` with `Key('player-pose')` (in reduced motion use keys `player-pose-start`/`player-pose-end`). Wire both `_openVideo` call sites to pass sets/reps/rest where the caller has them. Add the two credits to About.
- [ ] **Step 4: Run** `test/exercise_player_screen_test.dart test/exercise_video_url_test.dart test/exercise_video_screen_test.dart` → PASS.
- [ ] **Step 5: Device check** the player for a mapped and an unmapped exercise, light + dark.
- [ ] **Step 6: Commit** `git commit -m "feat(exercises): play exercise demos in the app"`

---

### Task 10: Training tab rebuild

**Files:**
- Modify: `lib/screens/routines_tab.dart` (whole screen composition; keep public `RoutinesTab`/`RoutinesTabState.reload()` and constructor callbacks)
- Test: `test/pv_training_test.dart`; update `test/routines_tab_test.dart`, `test/overhaul_training_test.dart`, `test/schedule_integration_test.dart`

**Interfaces:**
- Consumes: Tasks 2, 6, 8, 9.
- Produces: no new public API.

Composition (match `Training.dc.html`): header "Training" + ink pill "New plan" → builder. Active plan hero (`c.primary` fill, glow top-right, "Active plan", name, "{n} training days · {m} exercises", seven day chips Sat–Fri: training days bright, rest days dimmed with "Rest", today's chip white with primary text; tapping a chip selects that day below). Selected day section: `PvSectionHeader('{Weekday} · {day name}', 'Edit plan')`, exercise rows (`PvExerciseCover(showPlay: true)` → player; name; "{group} · {sets} × {min}–{max}"; "{rest}s rest" in primary; trailing arrow circle opens the per-exercise detail sheet `_ExerciseForm` restyled with `PvField`s), "Start this day" `PvPillButton` → `onStartDay`. Warm-ups and finishers appear as two compact `PvCard` lists under the exercises with "+ Add warm-up" / "+ Add finisher" (existing `_SubItemForm`, restyled). Other plans: `PvSectionHeader('Your plans')` rows with "Set active", "Edit", "Delete" in an overflow menu; delete uses the existing confirmation copy and ALSO deletes the plan's days/exercises/warm-ups/finishers in one transaction (add `PlanRepository.delete(String routineId)` with a test in `plan_repository_test.dart` asserting no orphan rows remain and that completed `session_logs` are untouched). Exercise library entry at the bottom → existing catalog screen. Empty state (no plans): illustration-free card "No plan yet" + "Build your first plan".

- [ ] **Step 1: Write failing tests** in `test/pv_training_test.dart`:
```dart
testWidgets('active plan hero lists Saturday to Friday chips', (t) async {
  final id = await seedPlanWithTwoExercises();
  await DatabaseService.instance.setActiveRoutine(id);
  await pumpPage(t, RoutinesTab());
  await settle(t);
  for (final d in ['Sat', 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri']) {
    expect(find.text(d), findsOneWidget);
  }
});

testWidgets('tapping a cover opens the player', (t) async {
  final id = await seedPlanWithTwoExercises();
  await DatabaseService.instance.setActiveRoutine(id);
  await pumpPage(t, RoutinesTab());
  await settle(t);
  await t.tap(find.byType(PvExerciseCover).first);
  await settle(t);
  expect(find.byType(ExercisePlayerScreen), findsOneWidget);
});

testWidgets('deleting a plan removes its rows but keeps history', (t) async {
  final id = await seedPlanWithTwoExercises();
  await seedCompletedSession(routineId: id); // helper: one session_logs row
  await PlanRepository().delete(id);
  expect(await DatabaseService.instance.getDaysForRoutine(id), isEmpty);
  final d = await DatabaseService.instance.database;
  expect(await d.query('exercises', where: 'day_id = ?', whereArgs: ['seed-d0']), isEmpty);
  expect(await d.query('session_logs', where: 'routine_id = ?', whereArgs: [id]), hasLength(1));
});

testWidgets('empty state offers to build a plan', (t) async {
  await clearAllRoutines(); // helper
  await pumpPage(t, RoutinesTab());
  await settle(t);
  expect(find.text('Build your first plan'), findsOneWidget);
});
```
(Use `seedPlanWithTwoExercises` with tag `SUN`; `seedCompletedSession`, `clearAllRoutines` are new helpers in `overhaul_test_support.dart`.)
- [ ] **Step 2: Run to fail.** - [ ] **Step 3: Implement.** - [ ] **Step 4: Run** the four Training test files + `plan_repository_test.dart` → PASS. - [ ] **Step 5: Device check.**
- [ ] **Step 6: Commit** `git commit -m "feat(training): rebuild training tab in soft periwinkle"`

---

### Task 11: Live workout and summary

**Files:**
- Modify: `lib/screens/today_tab.dart` (active-session view + completion summary), `lib/widgets/house/nv_set_row.dart` consumers → new `lib/widgets/pv/pv_set_row.dart`
- Create: `lib/widgets/pv/pv_ring.dart` (`PvRing({fraction, size, stroke, color, track, child})`)
- Test: `test/pv_workout_test.dart`; update `test/today_active_session_test.dart`

Composition (match `Workout.dc.html`): header "{day} · {i} of {n}" + elapsed `MM:SS` (tabular figures) + ink pill "Finish". Rest timer card (ink fill, glow, `PvRing` countdown, "+30s", "Skip") shown only while resting. Current exercise `PvCard`: cover (tap → player), name, "{group} · target {sets} × {min}–{max}", set table header "Set / Last time / kg / Reps", `PvSetRow`s (filled inputs radius 12 in `c.track`; active field outlined `c.primary`; done check `c.success` with white tick, semantics "Set n done" / "Mark set n done"), "+ Add set". "Up next" list with covers. Summary: glow, success medallion, duration/sets/volume/kcal tiles (`PvTile`s), "Done" pill. All existing session behaviour (timers, persistence, burn) unchanged — this task only recomposes.

- [ ] **Step 1: Failing tests**: (a) rest card appears after checking a set and disappears on "Skip"; (b) "+30s" extends remaining rest by 30; (c) check button semantics flip from "Mark set 1 done" to "Set 1 done"; (d) 360dp/1.5x no overflow during a session. Write them against the existing session-start helpers used in `today_active_session_test.dart` (copy its setup).
- [ ] **Step 2–4:** fail → implement → pass (`test/pv_workout_test.dart test/today_active_session_test.dart`).
- [ ] **Step 5: Device check** a full short workout on the emulator.
- [ ] **Step 6: Commit** `git commit -m "feat(workout): restyle live workout and summary"`

---

### Task 12: Progress

**Files:** Modify `lib/screens/progress_tab.dart`; create `lib/widgets/pv/pv_half_gauge.dart` only if Food needs it first (else Task 13); Test `test/pv_progress_test.dart`, update `test/progress*_test.dart`.

Composition (match `Progress.dc.html`): header "Progress" + date-range circle (existing segment/range behaviour). Volume `PvCard` with `PvCapsuleBars` (120dp tall, 30dp bars, Sat→Fri, highest day highlighted `c.warm` with an ink tooltip bubble showing kg; total kg chip in warm on peach-soft). Consistency `PvTile(blue)`: percentage, "{done} of {planned} planned workouts this month", `PvRing`. Personal-best `PvCard` (only when a PB exists in range). Two tiles: kcal burned (yellow), time training (peach). Existing history list and body-weight sections keep their data, restyled as `PvCard` rows. Saturday-first range text unchanged.

- [ ] Failing tests: Saturday-first bar labels; highlight lands on the max-volume day; consistency text uses real counts; no overflow at 360dp/1.5x. Then implement, pass, device check, commit `feat(progress): rebuild progress in soft periwinkle`.

---

### Task 13: Food

**Files:** Modify `lib/screens/food_tab.dart`; create `lib/widgets/pv/pv_half_gauge.dart` (`PvHalfGauge({fraction, centerValue, centerLabel})`, sunset gradient arc on `c.track`); Test `test/pv_food_test.dart`, update `test/food*_test.dart`.

Composition (match `Food.dc.html`): date + "Food" + search circle (opens existing food picker). Gauge card: kcal left in the centre, row "Target / Eaten / Workout" (workout shows "+{burn}" in success only when `count_burn_in_budget` is on, otherwise omitted). Macro tiles blue/yellow/peach with thin progress bars. Meal rows (Breakfast/Lunch/Dinner/Snacks) as `PvCard`s with tinted icon tiles, summary text or "Nothing logged yet", ink "+" circle (semantics "Add to {meal}"). Existing logging/undo behaviour unchanged.

- [ ] Failing tests: kcal-left equals target − eaten (+ burn when enabled); "+" opens the picker for the right meal; burn hidden when the switch is off; 360dp/1.5x. Implement, pass, device check, commit `feat(food): rebuild food in soft periwinkle`.

---

### Task 14: Settings and sub-screens

**Files:** Modify `lib/screens/settings_hub.dart`, `lib/screens/settings_screen.dart`, `lib/screens/about_screen.dart`, `lib/screens/profile_tab.dart`; Test `test/pv_settings_test.dart`, update `test/theme_picker_test.dart`, `test/settings*_test.dart`.

Composition (match `Settings.dc.html`): back circle + "Settings". Profile card (primary fill, glow, initial avatar, name, "{weight} · goal {target} by {month}", "Edit" → unified profile editor). Theme `PvSegmented` System/Light/Dark bound to `ThemeController.selectBrightness`. Grouped `PvCard` list rows with tinted icon tiles: Profile & goals, Nutrition targets (incl. burn switch and totals from v1.5), Training preferences, Reminders, Units ("kg · cm" trailing), then Backup & restore, About & credits. Footer "Offline. No account needed." Every sub-screen uses `PvField`, `PvSegmented`, `PvCard` rows and a `Switch` themed via `SwitchThemeData` (thumb `c.card`, track `c.primary` on / `c.track` off) added to `LockoutTheme.build`. Delete the accent swatches and scheme-style picker UI.

- [ ] Failing tests: tapping "Dark" switches `ThemeController.instance.themeMode` to dark and persists `dark|...`; no accent or style controls exist (`find.text('Accent')`, `find.text('Style')` → nothing); backup and restore rows still reachable; 360dp/1.5x. Implement, pass, device check light+dark, commit `feat(settings): rebuild settings and theme choice`.

---

### Task 15: Onboarding — welcome, three steps, targets

**Files:** Modify `lib/screens/profile_setup_screen.dart`, `lib/services/profile_setup_service.dart` (step count and name field only); Test update `test/profile_setup_screen_test.dart`, `test/profile_setup_service_test.dart`, `test/profile_app_gate_test.dart`; new `test/pv_onboarding_test.dart`.

**Interfaces:**
- Consumes: `ProfileSetupService.load/saveDraft/complete`, `ProfileSetupDraft` (`values`, `step`, `errorsAt(step)`).
- Produces: `ProfileSetupService.stepCount == 3`; new field key `'name'` in the draft and in the completed profile (stored under setting `'profile_name'`; `complete` writes it in the same transaction). Old drafts with `step` 0..4 map to the new pages: `0→0` (You), `1,2→1` (Body & goal), `3,4→2` (Activity & review) — implement as `static int migrateStep(int old)` with a unit test. Validation per new page: page 0 = age + sex (+ name optional, trimmed, max 30 chars); page 1 = weight, height, goal intent, target weight, weeks (merge the old measurements + goal `errorsAt` checks); page 2 = activity + days.

Composition (match `Welcome.dc.html`, `OnbYou.dc.html`, `OnbBody.dc.html`, `OnbActivity.dc.html`, `OnbDone.dc.html`):
- Welcome (only when `needsSetup` and not editing): glow, app mark tile, "Lockout", "Train smart. Stay private.", one-line privacy promise, three feature rows, "Get started", text button "I have a backup to restore" (existing `restoreBackup` path).
- Steps: back circle + 3-segment progress (`Semantics(value: 'Step n of 3')`), "Step n of 3", title, fields as in the artboards (cm/ft and kg/lb unit toggles keep the existing unit logic and drafts), pace hint tile on page 2 computed from existing goal maths, summary card with "Edit" jumping to page 0 on page 3. Continue saves the draft (existing `saveDraft` with baseline). Keyboard never covers the focused field (`Scrollable.ensureVisible` on focus; bottom button inside `SafeArea` above the keyboard).
- Targets (after successful `complete`, not when editing): glow, success medallion, "You're all set, {name or 'there'}", kcal + macro tiles from the existing nutrition planner, "Build my training plan" → `PlanBuilderScreen` (then main shell), "Skip for now" → main shell (`onCompleted`).
- Editing mode (Settings → Profile & goals) shows the three steps without Welcome/Targets, title "Edit profile", final button "Save changes".

- [ ] **Step 1: Failing tests** (`test/pv_onboarding_test.dart`):
```dart
test('old five-step drafts land on the right new page', () {
  expect([0, 1, 2, 3, 4].map(ProfileSetupService.migrateStep), [0, 1, 1, 2, 2]);
});
testWidgets('first launch shows welcome, then three steps, then targets', (t) async {
  await wipeProfile(); // helper: clears profile + drafts so needsSetup is true
  await pumpPage(t, ProfileGate(child: const Text('main')));
  await settle(t);
  expect(find.text('Train smart.\nStay private.'), findsOneWidget);
  await t.tap(find.text('Get started')); await settle(t);
  expect(find.text('Step 1 of 3'), findsOneWidget);
  await t.enterText(find.widgetWithText(TextField, 'Liad').hitTestable().first, 'Liad');
  // fill age 30, pick Male, continue; fill 175 cm, 78.5 kg, Lose fat, 72 kg, continue;
  // pick Lightly active, days 5, Finish setup — use the field labels from the artboards
  // ...
  expect(find.textContaining("You're all set"), findsOneWidget);
  await t.tap(find.text('Skip for now')); await settle(t);
  expect(find.text('main'), findsOneWidget);
});
testWidgets('nothing is written before Finish setup', (t) async { /* assert no body_logs row and needsSetup still true after page 2 */ });
testWidgets('restore link stays on the welcome screen', (t) async { /* find 'I have a backup to restore' */ });
testWidgets('each step fits 360dp at 1.5x with the keyboard open', (t) async { /* viewInsets bottom 300 */ });
```
Write the elided bodies fully when implementing (the field labels are fixed by the artboards: "What should we call you?", "Age", "Sex, for the calorie formula", "Height", "Weight now", "Goal", "Target weight", "By", "Training days a week"). Keep every existing service test green; adjust only step-index expectations via `migrateStep`.
- [ ] **Step 2–4:** fail → implement → pass (all profile tests + `pv_onboarding_test.dart`).
- [ ] **Step 5: Device check** a fresh install (`adb shell pm clear` on the emulator only, never the user's phone) through all pages, light + dark, plus an upgrade from the current build retaining data.
- [ ] **Step 6: Commit** `git commit -m "feat(onboarding): add welcome, three steps and targets"`

---

### Task 16: Remove the old system and update the rules

**Files:**
- Delete: `lib/theme/lockout_shapes.dart`, `lib/theme/accents.dart`, `lib/theme/scheme_style.dart`, `lib/theme/palette.dart`, `lib/theme/lockout_semantics.dart` (after moving any still-used semantic colour into `LockoutColors`), unused `lib/widgets/house/*` and `lib/widgets/*` files (verify each with `grep -r "<file stem>" lib test` before deleting), old font TTFs + OFL files, tests that only covered deleted code (`lockout_shapes_test`, `expressive_contract_test`, `nv_navigation_bar_test`, `bottom_nav_test`, ...)
- Modify: `pubspec.yaml` (remove `material_new_shapes`), `test/fonts_bundled_test.dart`, `AGENTS.md` (§2/§3 visual rules replaced by a short "Soft Periwinkle contract" pointing to the spec), `.spine/config.md` (Stack/Conventions lines: Plus Jakarta Sans, no `material_new_shapes`, `LockoutColors` token rule, Pv catalog under `lib/widgets/pv/`), `.spine/context.md` (retire Nuvetrix/Expressive terms; add Pv catalog, Plan draft, Exercise media, Muscle map, Cover tile), `README.md` (credits + new screenshots later), `DESIGN.md`
- Create: `test/pv_contract_test.dart`

- [ ] **Step 1: Write the contract test**
```dart
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

Iterable<File> _dart(String dir) => Directory(dir).listSync(recursive: true)
    .whereType<File>().where((f) => f.path.endsWith('.dart'));

void main() {
  test('no literal colours outside the token layer', () {
    final allowed = {'lockout_colors.dart', 'lockout_theme.dart'};
    final bad = <String>[];
    for (final f in [..._dart('lib/screens'), ..._dart('lib/widgets'), ..._dart('lib/theme')]) {
      if (allowed.any(f.path.endsWith)) continue;
      final src = f.readAsStringSync();
      if (RegExp(r'Color\(0x|Colors\.(white|black|grey)').hasMatch(src)) bad.add(f.path);
    }
    expect(bad, isEmpty);
  });

  test('no uppercase transforms or all-caps literals in UI code', () {
    final bad = <String>[];
    for (final f in [..._dart('lib/screens'), ..._dart('lib/widgets')]) {
      final src = f.readAsStringSync();
      if (src.contains('.toUpperCase()') && !f.path.endsWith('models.dart')) bad.add(f.path);
    }
    expect(bad, isEmpty);
  });

  test('retired packages and widgets are gone', () {
    expect(File('pubspec.yaml').readAsStringSync(), isNot(contains('material_new_shapes')));
    expect(File('lib/theme/lockout_shapes.dart').existsSync(), isFalse);
  });

  test('licences for bundled art ship', () {
    expect(File('assets/exercises/LICENSE-everkinetic.txt').existsSync(), isTrue);
    expect(File('assets/licenses/LICENSE-react-body-highlighter.txt').existsSync(), isTrue);
    expect(File('assets/fonts/OFL-PlusJakartaSans.txt').existsSync(), isTrue);
  });
}
```
(Weekday tag strings like 'SUN' are data, not UI copy; if the uppercase test flags a legitimate data use, move that code out of `lib/screens`/`lib/widgets` rather than weakening the test.)
- [ ] **Step 2: Run to fail**, then delete/clean until it passes.
- [ ] **Step 3: Full suite + analyzer**
Run: `C:\src\flutter\bin\flutter.bat test --concurrency=1 > .spine/pv-final-tests.log 2>&1; tail -5 .spine/pv-final-tests.log` → "All tests passed!".
Run: `C:\src\flutter\bin\flutter.bat analyze > .spine/pv-final-analysis.log; tail -3 .spine/pv-final-analysis.log` → no errors or warnings (pre-existing infos allowed; list them).
- [ ] **Step 4: Commit** `git commit -m "refactor(ui): remove expressive system and record new rules"`

---

### Task 17: Final device QA

- [ ] Build `C:\src\flutter\bin\flutter.bat build apk --debug`; install `-r` on emulator `lockout_qa` with existing QA data. Walk: onboarding (fresh, on a cleared emulator profile only), Today, Training, builder (create + edit), player (mapped + unmapped), live workout to summary, Progress, Food, Settings (theme switch), backup export/restore. Capture light, dark and 360dp/1.5x screenshots to `.spine/qa/pv-final/`. Compare each with its artboard; fix mismatches in the owning task's files with a test where behaviour changed.
- [ ] Check `adb logcat -d | grep -E "flutter|FATAL|Exception"` is clean.
- [ ] Write `docs/spine/qa/2026-11-29-soft-periwinkle-verification.md` (what was checked, screenshots, test/analyzer logs, limits: no TalkBack pass unless done).
- [ ] Ask the user before installing on their Pixel 10 Pro or releasing; never commit, push or publish without their request.

---

## Self-review notes

- Spec §3.1 tokens/nav → Tasks 1–3; §3.2 screens → Tasks 4, 10–14; §3.3 builder → Tasks 5–6; §3.4 onboarding → Task 15; §3.5 media → Tasks 7–9; §3.6 rules/cleanup → Task 16; §5 data rules → Global Constraints + Tasks 1, 5, 15; §6 QA → every task's device step + Task 17.
- Found while mapping: foreign-key cascades are not enabled, so `deleteRoutine`/`deleteDay` leave orphan rows today. Tasks 5 and 10 delete children explicitly inside transactions; existing orphans are harmless and left alone (no data migration).
- Names are consistent across tasks: `PlanDraft`, `DraftDay`, `DraftExercise`, `PlanRepository.load/save/delete`, `ExerciseMedia.forName`, `ExerciseMediaInfo`, `MuscleRegion`, `MusclePolygons`, `PvMuscleMap`, `PvExerciseCover`, `ExercisePlayerScreen`, `PlanBuilderScreen`, `PvNavBar.reservedHeight`, `LockoutColors.of`.
