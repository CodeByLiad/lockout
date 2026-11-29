import 'package:flutter/material.dart';

import '../services/database_service.dart';
import 'accents.dart';
import 'lockout_theme.dart';
import 'scheme_style.dart';

/// The brightness axis: what the user asked for, not what is on screen.
///
/// `system` is a real choice rather than the absence of one, which is why it
/// is a value here instead of a null brightness.
enum LockoutBrightnessChoice {
  system('system'),
  light('light'),
  dark('dark');

  const LockoutBrightnessChoice(this.key);

  final String key;

  static LockoutBrightnessChoice byKey(String key) {
    for (final choice in values) {
      if (choice.key == key) return choice;
    }
    return system;
  }
}

/// Owns which appearance is active and turns it into `ThemeData`.
///
/// A `ChangeNotifier` rather than an `InheritedWidget` of its own: the app
/// root listens once and rebuilds `MaterialApp`, which is all the framework
/// needs to repaint every `Theme.of(context)` reader beneath it.
///
/// Soft Periwinkle has one axis: brightness (System / Light / Dark). The
/// accent and scheme-style axes are retired; the stored key keeps its
/// three-part shape so older builds can still read it.
///
/// There is still no wallpaper axis. Material You was removed with the
/// `dynamic_color` dependency because the house system forbids
/// wallpaper-derived colour (section 2): an app whose surfaces come from the
/// phone stops looking like the family it belongs to.
class ThemeController extends ChangeNotifier {
  ThemeController._();

  static final ThemeController instance = ThemeController._();

  static const String _settingKey = 'theme_key';

  /// The three axes are stored in one setting as `brightness|accent|style`,
  /// so the schema does not change. A single separator rather than JSON: the
  /// fields are short closed sets with no separator in any key.
  static const String _separator = '|';

  LockoutBrightnessChoice _brightness = LockoutBrightnessChoice.system;

  LockoutBrightnessChoice get brightnessChoice => _brightness;

  /// Retired axis. Kept only so the old Settings screen compiles until it is
  /// rebuilt (Task 14); it no longer affects the theme.
  @Deprecated('Accents are retired; Soft Periwinkle has one palette.')
  LockoutAccent get accent => LockoutAccent.fallback;

  /// Retired axis, see [accent].
  @Deprecated('Scheme styles are retired; Soft Periwinkle has one palette.')
  LockoutSchemeStyle get style => LockoutSchemeStyle.fallback;

  ThemeData get lightTheme => _themeFor(Brightness.light);

  /// Always non-null now.
  ///
  /// The old controller returned null unless a dynamic scheme was in force,
  /// because an authored scheme carried its own brightness and offering a
  /// second one would let the system override an explicit choice. With
  /// brightness as its own axis that problem is gone: `themeMode` says which
  /// of the two to use, so both can always be supplied.
  ThemeData get darkTheme => _themeFor(Brightness.dark);

  ThemeData _themeFor(Brightness brightness) => LockoutTheme.build(brightness);

  ThemeMode get themeMode => switch (_brightness) {
        LockoutBrightnessChoice.system => ThemeMode.system,
        LockoutBrightnessChoice.light => ThemeMode.light,
        LockoutBrightnessChoice.dark => ThemeMode.dark,
      };

  /// Reads the saved choice. Call before the first frame so the app never
  /// flashes the default theme on top of the chosen one.
  ///
  /// Writes back whenever the stored value was in the old format, so the
  /// migration happens once rather than on every launch.
  Future<void> load() async {
    final saved = await readStoredChoice();
    final brightness = _resolve(saved);
    _brightness = brightness;

    final canonical = _encode(brightness);
    if (saved != canonical) {
      try {
        await DatabaseService.instance.saveSetting(_settingKey, canonical);
      } catch (_) {
        // The write is an optimisation, not the migration: the resolved
        // choice is already in the fields above. `main` awaits this before
        // `runApp`, so letting the failure out would replace the app with a
        // blank screen on every launch, with no widget alive to offer a way
        // back. Dropping it costs one re-migration next launch instead, and
        // the stored value is left intact for it — never cleared.
      }
    }
    notifyListeners();
  }

  /// The stored choice, behind a seam, because a throw out of it is
  /// reachable and otherwise untestable.
  ///
  /// [load] is the FIRST await in the Settings import tail. A throw here is
  /// the only way that tail reaches its outer catch before `_loadSettings()`
  /// has run — the case where every field on screen still holds a pre-import
  /// value while the toast would otherwise report a clean read-back. Nothing
  /// a backup file can carry reproduces it: `user_settings.value` is
  /// `TEXT NOT NULL`, so a null aborts the restore before the tail runs and a
  /// JSON number is converted to text by the column's own affinity. What is
  /// left is the unenumerable class — a disk error, a schema the running
  /// build does not know — and the read is two singletons down with no
  /// injected collaborator, so this is the seam, written the way
  /// `ScheduleService.calendarDay` is. Tests that replace it must restore it.
  @visibleForTesting
  static Future<String> Function() readStoredChoice = defaultReadStoredChoice;

  /// The production read [readStoredChoice] holds unless a test replaces it.
  static Future<String> defaultReadStoredChoice() =>
      DatabaseService.instance.getSetting(_settingKey, defaultValue: '');

  /// Persist first, then commit.
  ///
  /// The write is the part that can fail, so the field is only moved once
  /// the database has taken the value. The alternative — assign, then write —
  /// leaves the controller claiming a choice the database refused, with no
  /// `notifyListeners` to repaint the app to match, and the equality guard
  /// below then turns the user's retry into a no-op. The throw is deliberate:
  /// the caller shows the failure.
  /// What the most recent call is trying to store, which is not what the
  /// fields say while a write is in flight.
  ///
  /// The equality guard has to compare against this rather than against the
  /// field, or the "I tapped the wrong one, tap back" gesture loses: tap
  /// teal, then lime before the first write lands, and a guard reading
  /// `_accent` still sees lime, returns early, writes nothing — and teal
  /// then commits underneath. The user's last choice is the one that must
  /// win.
  LockoutBrightnessChoice? _pendingBrightness;

  Future<void> selectBrightness(LockoutBrightnessChoice choice) async {
    if (choice == (_pendingBrightness ?? _brightness)) return;
    _pendingBrightness = choice;
    try {
      await DatabaseService.instance.saveSetting(_settingKey, _encode(choice));
      // Commit only while this call is still the latest selection: a newer
      // tap owns the choice, and committing here would repaint the app in a
      // choice the user has already moved away from.
      if (_pendingBrightness != choice) return;
      _brightness = choice;
      notifyListeners();
    } finally {
      // Cleared only if this call is still the latest; a newer selection owns
      // the slot and will clear it when its own write returns.
      if (_pendingBrightness == choice) _pendingBrightness = null;
    }
  }

  /// Retired. Kept so the old Settings screen compiles until Task 14.
  @Deprecated('Accents are retired; Soft Periwinkle has one palette.')
  Future<void> selectAccent(LockoutAccent accent) async {}

  /// Retired. Kept so the old Settings screen compiles until Task 14.
  @Deprecated('Scheme styles are retired; Soft Periwinkle has one palette.')
  Future<void> selectStyle(LockoutSchemeStyle style) async {}

  /// Still the three-part `brightness|accent|style` form, so a backup read by
  /// an older build keeps working. The accent and style parts are fixed.
  static String _encode(LockoutBrightnessChoice brightness) =>
      '${brightness.key}${_separator}lime${_separator}tonal';

  /// The keys of the palette system that preceded the six named schemes.
  ///
  /// They used to migrate in two hops — `schemes.dart` mapped them onto one
  /// of the six, and the six map to an axis pair below. That file is gone,
  /// so the first hop is folded in here. Dropping it would silently reset
  /// the appearance of every install that has not launched since the
  /// Jinatra layer was deleted.
  static const Map<String, String> _preSchemeKeys = {
    'carbon_lime': 'graphite',
    'midnight_cyan': 'indigo',
    'ash_amber': 'ember',
    'void_magenta': 'graphite',
    'jinatra_cream': 'paper',
    'paper_press': 'paper',
    'mint_lab': 'frost',
    'sunblock': 'linen',
  };

  /// The brightness each retired scheme was authored at.
  ///
  /// Waking up to a white app because a palette was retired is the one
  /// outcome worse than losing the exact hue, so brightness is preserved
  /// exactly.
  static const Map<String, LockoutBrightnessChoice> _legacyBrightness = {
    'graphite': LockoutBrightnessChoice.dark,
    'ember': LockoutBrightnessChoice.dark,
    'indigo': LockoutBrightnessChoice.dark,
    'paper': LockoutBrightnessChoice.light,
    'linen': LockoutBrightnessChoice.light,
    'frost': LockoutBrightnessChoice.light,
    'dynamic': LockoutBrightnessChoice.system,
  };

  /// Reads every format, keeping only the brightness.
  ///
  /// A separated value (two- or three-part) keeps its first field. A value
  /// with no separator is a retired scheme key (or junk) and maps to the
  /// brightness it was authored at. Junk falls back to system; the caller
  /// rewrites the setting, never clears it.
  static LockoutBrightnessChoice _resolve(String saved) {
    if (saved.contains(_separator)) {
      return LockoutBrightnessChoice.byKey(saved.split(_separator).first);
    }
    return _legacyBrightness[_preSchemeKeys[saved] ?? saved] ??
        LockoutBrightnessChoice.system;
  }

  /// Returns the controller to its fresh-install state.
  ///
  /// The singleton outlives an individual test, so without this a suite that
  /// selected `coral` would leak that choice into the next one.
  @visibleForTesting
  void resetForTest() {
    _brightness = LockoutBrightnessChoice.system;
    _pendingBrightness = null;
  }
}
