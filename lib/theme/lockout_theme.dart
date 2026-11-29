import 'package:flutter/material.dart';

import 'lockout_colors.dart';
import 'lockout_motion.dart';
import 'lockout_semantics.dart';

/// Builds the app's `ThemeData` from a colour scheme.
///
/// There is deliberately no static colour accessor here. The token class this
/// replaces exposed colours without a `BuildContext`, which is what made a
/// dynamic (Material You) scheme impossible to support: the platform scheme
/// only exists below the widget that resolves it. Everything a widget needs
/// arrives through `Theme.of(context)`; the constants below are the only
/// things safe to read statically, because none of them are colours.
class LockoutTheme {
  LockoutTheme._();

  // Shape scale. SHAPE IS A STATE, NOT A CONSTANT: every interactive
  // surface carries a rest radius and an active (pressed or selected)
  // radius and animates between them. The pairs come from
  // `docs/design/nuvetrix-app-design-system.md` section 5.2.
  static const double radiusButtonRest = 999;
  static const double radiusButtonActive = 12;
  static const double radiusButtonLargeActive = 16;

  static const double radiusRowRest = 8;
  static const double radiusRowActive = 20;

  static const double radiusChipRest = 12;
  static const double radiusChipActive = 999;

  static const double radiusSegmentInner = 8;
  static const double radiusSegmentEnd = 22;

  /// The outer corners of a connected group's first and last child.
  static const double radiusGroupEnd = 26;

  /// How far apart rows sit inside a connected group.
  static const double groupGap = 3;

  /// How far a pressed surface shrinks.
  static const double pressScale = 0.97;

  // Non-interactive surfaces keep a single radius: shape-as-state applies to
  // interaction, and a dialog does not have a pressed state.
  static const double radiusCard = 28;
  static const double radiusDialog = 32;
  static const double radiusSheet = 32;
  static const double radiusField = 16;
  static const double radiusPill = 999;

  /// The family's signature card outline — 36dp on three corners, 12dp on
  /// the bottom-left.
  ///
  /// Static rather than a rest/active pair: the house document makes this
  /// outline the identity of a hero card, and a card has no pressed state.
  static const RoundedRectangleBorder heroCardShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.only(
      topLeft: Radius.circular(36),
      topRight: Radius.circular(36),
      bottomRight: Radius.circular(36),
      bottomLeft: Radius.circular(12),
    ),
  );

  // 8dp spacing grid.
  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 16;
  static const double spaceLg = 24;
  static const double spaceXl = 32;

  static const double screenPadding = 20;
  static const double cardPadding = 16;

  /// The hero card's own padding, section 8. It is the one card the house
  /// document pads differently from the rest, so it needs its own token: a
  /// 22 typed at the call site is exactly what the raw-padding guard exists
  /// to catch.
  static const double heroCardPadding = 22;
  static const double sectionGap = 28;

  /// The gap between a section heading and its content.
  static const double headingGap = 12;

  /// Bottom padding for a scrollable screen that carries both a nav bar and
  /// a FAB, so the last row is never hidden behind either.
  static const double scrollBottomPadding = 128;

  static const double navBarHeight = 80;
  static const double minTouchTarget = 48;
  static const double controlHeight = 52;

  /// The fixed height of a `StatTile` in a stat grid.
  ///
  /// Stated here rather than derived from tile width by a `childAspectRatio`,
  /// because a tile's content height has nothing to do with how wide the
  /// screen is: a ratio makes every narrower column a shorter tile, so the
  /// same grid that fits on a 430dp phone clips on a 360dp one.
  ///
  /// The number is set by text scale, not by design taste. It was 72, sized
  /// against Inter's `labelSmall` at 11pt with 1.2 leading — a 13.2dp label
  /// line. The house scale makes `labelSmall` 12/16, a 16dp line, so the
  /// tile needs 2.8dp more and 72 overflowed by exactly 3dp at text scale
  /// 1.15. The face change is incidental; the label style is the cause.
  ///
  /// 80 is the next step on the 8dp grid above the measured need, and the
  /// smallest that survives Android's "Large" font setting — the largest
  /// step a user reaches without opening accessibility settings.
  /// `measured_constants_test.dart` measures it against the real styles and
  /// `body_tab_test.dart` pins it.
  static const double statTileHeight = 80;

  /// The one bundled family, Plus Jakarta Sans (static 400-800).
  static const String fontFamily = 'PlusJakartaSans';

  // Legacy role names, kept for callers not yet rebuilt. All resolve to the
  // single Soft Periwinkle family.
  static const String fontDisplay = fontFamily;
  static const String fontBody = fontFamily;
  static const String fontMono = fontFamily;

  /// The house type scale, stated rather than derived.
  ///
  /// Sizes, weights, line heights and tracking come from
  /// `docs/design/nuvetrix-app-design-system.md` section 4.1. They are
  /// written out instead of scaled from one base size so that changing
  /// `titleMedium` cannot silently move `bodySmall` with it.
  ///
  /// Flutter's `letterSpacing` is in logical pixels, not em, so each em
  /// figure from the house document is multiplied by its own size here.
  ///
  /// `displaySmall` and `headlineSmall` have no house entry: the document's
  /// scale has thirteen styles and Flutter's `TextTheme` has fifteen. They
  /// are interpolated between their neighbours at the same family, weight
  /// and tracking ratio, and are the only two styles in this method not
  /// copied from the document.
  static TextTheme textThemeFor(ColorScheme colors) {
    TextStyle display(
      double size,
      FontWeight weight,
      double lineHeight,
      double em, {
      Color? color,
    }) {
      return TextStyle(
        fontFamily: fontDisplay,
        fontSize: size,
        fontWeight: weight,
        height: lineHeight / size,
        letterSpacing: size * em,
        color: color ?? colors.onSurface,
      );
    }

    TextStyle body(
      double size,
      FontWeight weight,
      double lineHeight, {
      Color? color,
    }) {
      return TextStyle(
        fontFamily: fontBody,
        fontSize: size,
        fontWeight: weight,
        height: lineHeight / size,
        letterSpacing: 0,
        color: color ?? colors.onSurface,
      );
    }

    return TextTheme(
      displayLarge: display(44, FontWeight.w800, 46, -0.03),
      displayMedium: display(36, FontWeight.w800, 38, -0.03),
      displaySmall: display(32, FontWeight.w800, 34, -0.03),
      headlineLarge: display(28, FontWeight.w800, 31, -0.025),
      headlineMedium: display(22, FontWeight.w700, 26, -0.02),
      headlineSmall: display(20, FontWeight.w700, 24, -0.02),
      titleLarge: display(19, FontWeight.w700, 23, -0.01),
      titleMedium: body(16, FontWeight.w700, 22),
      titleSmall: body(14, FontWeight.w600, 20),
      bodyLarge: body(17, FontWeight.w400, 25),
      bodyMedium: body(15, FontWeight.w400, 22),
      bodySmall: body(13, FontWeight.w400, 18, color: colors.onSurfaceVariant),
      labelLarge: body(15, FontWeight.w600, 20),
      labelMedium: body(13, FontWeight.w700, 18),
      labelSmall: body(12, FontWeight.w600, 16,
          color: colors.onSurfaceVariant),
    );
  }

  /// The one big number on a hero card — the house `countdown` style.
  ///
  /// Not part of `TextTheme` because Flutter has no slot for it. At most one
  /// per screen; the house document is explicit about that.
  static TextStyle countdown(ColorScheme colors, {Color? color}) {
    return TextStyle(
      fontFamily: fontDisplay,
      fontSize: 88,
      fontWeight: FontWeight.w800,
      height: 72 / 88,
      letterSpacing: 88 * -0.05,
      color: color ?? colors.onSurface,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  /// Style for anything that must align in a column — set/rep/weight tables,
  /// the rest timer, log rows.
  ///
  /// Mono, so a digit does not change width between 1 and 8 and a column of
  /// numbers does not shimmer as it counts down. The house `numericTable`
  /// style.
  ///
  /// The house document defines no monospace face of its own; this is
  /// deviation register entry D1, and the role was filed upstream before use.
  ///
  /// [height] defaults to null, meaning the face's own metrics. The house
  /// `numericTable` leading — [numericTableHeight] — was authored for a 15pt
  /// table row, and applying that ratio at every call size is a category
  /// error: it gives a 28pt display numeral a table's airiness, and it is
  /// what pushed the stat tile 3dp past its box when this style first took
  /// the house metrics. Pass it explicitly where a real column of figures
  /// needs the house row rhythm.
  static TextStyle numeric(
    BuildContext context, {
    double size = 15,
    FontWeight weight = FontWeight.w700,
    Color? color,
    double? height,
  }) {
    return TextStyle(
      fontFamily: fontMono,
      fontSize: size,
      fontWeight: weight,
      height: height,
      color: color ?? Theme.of(context).colorScheme.onSurface,
      letterSpacing: 0,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  /// The house `numericTable` leading, 15/22. See [numeric].
  ///
  /// The style's weight is 700, not the 500 the house table first carried:
  /// JetBrains Mono is bundled at 400 and 700 only, so a 500 request matches
  /// down to Regular and the weight silently stops meaning anything. The
  /// house document was corrected to agree.
  static const double numericTableHeight = 22 / 15;

  /// A shape that answers the interaction state, which is what the contract
  /// means by shape-as-state: a surface carries a rest radius and an active
  /// (pressed or selected) radius and resolves between them.
  ///
  /// `WidgetStateProperty` rather than an animated widget, because component
  /// themes have no build context to animate in. `MorphingSurface` is the
  /// animated form, for surfaces a screen owns directly.
  static WidgetStateProperty<OutlinedBorder?> _statefulShape(
    double rest,
    double active, {
    BorderSide? side,
  }) {
    return WidgetStateProperty.resolveWith((states) {
      final engaged = states.contains(WidgetState.pressed) ||
          states.contains(WidgetState.selected);
      return _rounded(engaged ? active : rest, side: side);
    });
  }

  static RoundedRectangleBorder _rounded(double radius, {BorderSide? side}) {
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: side ?? BorderSide.none,
    );
  }

  /// Builds the Soft Periwinkle theme for [brightness].
  static ThemeData build(Brightness brightness) => _buildSoft(brightness);

  static ThemeData _buildSoft(Brightness brightness) {
    final c =
        brightness == Brightness.light ? LockoutColors.light : LockoutColors.dark;
    final error = brightness == Brightness.light
        ? const Color(0xFFB3261E)
        : const Color(0xFFF2B8B5);
    final scheme = ColorScheme(
      brightness: brightness,
      primary: c.primary,
      onPrimary: c.onPrimary,
      primaryContainer: c.primarySoft,
      onPrimaryContainer: c.ink,
      secondary: c.warm,
      onSecondary: c.onPrimary,
      secondaryContainer: c.tilePeach,
      onSecondaryContainer: c.onTile,
      tertiary: c.success,
      onTertiary: c.onPrimary,
      tertiaryContainer: c.successSoft,
      onTertiaryContainer: c.ink,
      error: error,
      onError: brightness == Brightness.light
          ? const Color(0xFFFFFFFF)
          : const Color(0xFF601410),
      surface: c.card,
      onSurface: c.ink,
      onSurfaceVariant: c.muted,
      surfaceContainerLowest: c.card,
      surfaceContainerLow: c.card,
      surfaceContainer: c.track,
      surfaceContainerHigh: c.track,
      surfaceContainerHighest: c.primarySoft,
      outline: c.muted,
      outlineVariant: c.track,
      shadow: const Color(0xFF000000),
      scrim: const Color(0xFF000000),
      inverseSurface: c.ink,
      onInverseSurface: c.card,
      inversePrimary: c.primarySoft,
    );
    // Screens not yet rebuilt still read LockoutSemantics, and its `of`
    // asserts when absent, so the soft theme carries one mapped onto the
    // Soft Periwinkle tokens.
    final semantics = LockoutSemantics(
      success: c.success,
      onSuccess: LockoutSemantics.onCategoryColor(c.success),
      warning: c.warm,
      danger: error,
      restDay: c.muted,
      chartLine: c.primary,
      chartFill: c.primarySoft,
      categoryRamp: [
        c.primary,
        c.warm,
        c.success,
        c.glowEnd,
        c.glowMid,
        c.muted,
      ],
      heroFill: c.primary,
      onHeroFill: c.onPrimary,
    );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: fontFamily,
    );
    TextStyle s(double size, FontWeight w, {double h = 1.3, double ls = 0}) =>
        TextStyle(
          fontFamily: fontFamily,
          fontSize: size,
          fontWeight: w,
          height: h,
          letterSpacing: ls,
          color: c.ink,
        );
    final text = TextTheme(
      displayLarge: s(44, FontWeight.w800, h: 1.05, ls: -1.2),
      displayMedium: s(40, FontWeight.w800, h: 1.06, ls: -1.1),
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
      extensions: <ThemeExtension<dynamic>>[c, semantics],
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: c.canvas,
        foregroundColor: c.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: c.ink,
        contentTextStyle: text.bodyMedium!.copyWith(color: c.card),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      // Settings switches: card thumb on a primary track when on, the
      // neutral track when off, with no outline in either state.
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStatePropertyAll(c.card),
        trackColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? c.primary : c.track,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Color(0x00000000)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.card,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
    );
  }

  /// The pre-overhaul Material 3 Expressive theme, built from an explicit
  /// scheme. Kept only so suites for screens not yet rebuilt still compile;
  /// removed with the old system in Task 16.
  static ThemeData legacy({
    required ColorScheme colors,
    required LockoutSemantics semantics,
  }) {
    final text = textThemeFor(colors);

    return ThemeData(
      useMaterial3: true,
      brightness: colors.brightness,
      colorScheme: colors,
      scaffoldBackgroundColor: colors.surface,
      textTheme: text,
      // Soft Periwinkle tokens ride along so rebuilt Pv* widgets still
      // resolve inside a legacy-themed test host.
      extensions: <ThemeExtension<dynamic>>[
        semantics,
        colors.brightness == Brightness.light
            ? LockoutColors.light
            : LockoutColors.dark,
      ],

      // Every component theme below sets `surfaceTintColor: transparent`.
      // M3's default tint overlays `primary` onto an elevated surface, which
      // on these dark schemes turns a raised card faintly green — the one
      // colour reserved for "complete". Tone is carried by the
      // surfaceContainer ladder instead.
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        foregroundColor: colors.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
      ),

      cardTheme: CardThemeData(
        color: colors.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        elevation: 1,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: _rounded(
          radiusCard,
          side: BorderSide(color: colors.outlineVariant, width: 1),
        ),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: colors.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: _rounded(radiusDialog),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium,
      ),

      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: colors.surfaceContainerLow,
        elevation: 6,
        showDragHandle: true,
        dragHandleColor: colors.outline,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(radiusSheet),
          ),
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, controlHeight),
          padding: const EdgeInsets.symmetric(horizontal: spaceLg),
          textStyle: text.labelLarge,
          // The press morph is animated by `_MaterialInterior` inside
          // `ButtonStyleButton`, which defaults to `kThemeChangeDuration`.
          // Pinning it to the fast tier keeps the one motion the theme layer
          // can reach on the shared vocabulary; it still cannot honour
          // reduced motion, because `build` has no context — see D10.
          animationDuration: LockoutMotion.springFast.duration,
        ).copyWith(
          // The button pill, not the large one: shape-as-state gives a
          // button pill -> 12 and reserves the pill -> 16 for the 60dp hero
          // control, which is `NvButton(large: true)` and styles itself.
          //
          // The size is NOT the reason, and saying it was got the number
          // wrong in the direction that matters: `minimumSize` three lines
          // up is `controlHeight`, 52, not 48 — the same 52-against-48
          // mismatch that moved Today's three framework buttons onto
          // `NvButton` in the first place. What makes 12 right here is that
          // this is an ordinary button rather than the hero one: it morphs
          // to the same 12 its outlined and text siblings do, or a sheet
          // with two buttons side by side presses one to 16 and the other
          // to 12.
          shape: _statefulShape(radiusButtonRest, radiusButtonActive),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, controlHeight),
          padding: const EdgeInsets.symmetric(horizontal: spaceLg),
          textStyle: text.labelLarge,
          foregroundColor: colors.onSurface,
          // The press morph is animated by `_MaterialInterior` inside
          // `ButtonStyleButton`, which defaults to `kThemeChangeDuration`.
          // Pinning it to the fast tier keeps the one motion the theme layer
          // can reach on the shared vocabulary; it still cannot honour
          // reduced motion, because `build` has no context — see D10.
          animationDuration: LockoutMotion.springFast.duration,
        ).copyWith(
          shape: _statefulShape(
            radiusButtonRest,
            radiusButtonActive,
            side: BorderSide(color: colors.outline),
          ),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, minTouchTarget),
          textStyle: text.labelLarge,
          // The press morph is animated by `_MaterialInterior` inside
          // `ButtonStyleButton`, which defaults to `kThemeChangeDuration`.
          // Pinning it to the fast tier keeps the one motion the theme layer
          // can reach on the shared vocabulary; it still cannot honour
          // reduced motion, because `build` has no context — see D10.
          animationDuration: LockoutMotion.springFast.duration,
        ).copyWith(
          shape: _statefulShape(radiusButtonRest, radiusButtonActive),
        ),
      ),

      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(minTouchTarget, minTouchTarget),
          foregroundColor: colors.onSurfaceVariant,
        ),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceContainerHigh,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: spaceMd,
          vertical: spaceMd,
        ),
        labelStyle: text.labelMedium,
        hintStyle: text.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
        suffixStyle: text.labelMedium,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusField),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusField),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusField),
          borderSide: BorderSide(color: colors.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusField),
          borderSide: BorderSide(color: colors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusField),
          borderSide: BorderSide(color: colors.error, width: 2),
        ),
      ),

      navigationBarTheme: NavigationBarThemeData(
        height: navBarHeight,
        backgroundColor: colors.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        // The house document assigns the nav indicator `secondaryContainer`
        // (sections 3.1 and 7.1), not the accent. The accent is for emphasis
        // on two or three elements per screen, and a persistent nav pill plus
        // the FAB would spend that budget before a screen drew anything.
        indicatorColor: colors.secondaryContainer,
        indicatorShape: const StadiumBorder(),
        elevation: 0,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return text.labelMedium?.copyWith(
            color:
                selected ? colors.onSecondaryContainer : colors.onSurfaceVariant,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            // Paired with the indicator, not with the accent. When the
            // indicator moved to `secondaryContainer` this was left on
            // `onPrimaryContainer`, which in dark is the accent's near-black
            // ink — 1.08:1 on the new pill, so the selected tab's icon
            // vanished while all four unselected ones stayed bright.
            color: selected
                ? colors.onSecondaryContainer
                : colors.onSurfaceVariant,
          );
        }),
      ),

      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: colors.secondaryContainer,
          selectedForegroundColor: colors.onSecondaryContainer,
          foregroundColor: colors.onSurfaceVariant,
          side: BorderSide(color: colors.outlineVariant),
          textStyle: text.labelLarge,
          minimumSize: const Size(0, minTouchTarget),
        ).copyWith(
          // The bar's own outline only. `SegmentedButton` hardcodes each
          // segment's shape (`segment_button.dart`'s `segmentStyleFor`), and
          // resolves this style with `selected` permanently set for a
          // single-select group, so a state-resolved shape here would be
          // both inert and misleading. The house section 5.2 segment shapes
          // are therefore not implementable through the theme; see the
          // deviation register.
          shape: WidgetStatePropertyAll(_rounded(radiusSegmentEnd)),
        ),
      ),

      chipTheme: ChipThemeData(
        backgroundColor: colors.surfaceContainerHigh,
        selectedColor: colors.secondaryContainer,
        side: BorderSide(color: colors.outlineVariant),
        labelStyle: text.labelMedium!,
        shape: _ChipBorder(BorderSide(color: colors.outlineVariant)),
        padding: const EdgeInsets.symmetric(
          horizontal: spaceSm,
          vertical: spaceXs,
        ),
      ),

      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.primary,
        linearTrackColor: colors.surfaceContainerHighest,
        linearMinHeight: 8,
        circularTrackColor: colors.surfaceContainerHighest,
      ),

      dividerTheme: DividerThemeData(
        color: colors.outlineVariant,
        thickness: 1,
        space: spaceLg,
      ),

      listTileTheme: ListTileThemeData(
        titleTextStyle: text.titleSmall,
        subtitleTextStyle: text.bodySmall,
        iconColor: colors.onSurfaceVariant,
        shape: _rounded(radiusRowRest),
        // The pressed radius is applied by `MorphingSurface` where a row is
        // interactive; `ListTileThemeData.shape` takes no state resolver.
        contentPadding: const EdgeInsets.symmetric(horizontal: spaceMd),
        minTileHeight: minTouchTarget,
      ),

      snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.inverseSurface,
        contentTextStyle:
            text.bodyMedium?.copyWith(color: colors.onInverseSurface),
        // `inversePrimary`, the primary tone meant for an inverse-surface
        // background. Nothing in this app builds a `SnackBarAction` today,
        // so this line has never painted; it is stated correctly so that the
        // first one that does is readable. `contrast_matrix_test.dart` holds
        // the pairing at >= 4.5:1 across all thirty appearances, and
        // `undo_banner.dart` (which borrows these colours) is the live
        // consumer.
        actionTextColor: colors.inversePrimary,
        behavior: SnackBarBehavior.floating,
        shape: _rounded(radiusField),
        insetPadding: const EdgeInsets.all(spaceMd),
      ),

      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colors.primaryContainer,
        foregroundColor: colors.onPrimaryContainer,
        elevation: 4,
        shape: _rounded(radiusDialog),
      ),

      popupMenuTheme: PopupMenuThemeData(
        color: colors.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        shape: _rounded(radiusField),
        textStyle: text.bodyMedium,
      ),

      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.onPrimary
              : colors.outline,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.primary
              : colors.surfaceContainerHighest,
        ),
      ),

      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: colors.inverseSurface,
          borderRadius: BorderRadius.circular(radiusChipRest),
        ),
        textStyle: text.labelMedium?.copyWith(color: colors.onInverseSurface),
      ),
    );
  }
}

/// A chip outline that answers selection: 12dp at rest, a full pill once
/// chosen, per the house document's section 5.2.
///
/// `ChipThemeData.shape` takes a plain `OutlinedBorder`, so a constant there
/// can never morph. Flutter resolves it against the chip's states only when
/// it is also a `WidgetStateOutlinedBorder`, which is what this is.
@immutable
class _ChipBorder extends RoundedRectangleBorder
    implements WidgetStateOutlinedBorder {
  const _ChipBorder(BorderSide side)
      : super(
          side: side,
          borderRadius: const BorderRadius.all(
            Radius.circular(LockoutTheme.radiusChipRest),
          ),
        );

  @override
  OutlinedBorder? resolve(Set<WidgetState> states) {
    final radius = states.contains(WidgetState.selected)
        ? LockoutTheme.radiusChipActive
        : LockoutTheme.radiusChipRest;
    return RoundedRectangleBorder(
      side: side,
      borderRadius: BorderRadius.all(Radius.circular(radius)),
    );
  }
}
