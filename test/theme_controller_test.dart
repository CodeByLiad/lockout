import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/main.dart';
import 'package:lockout/services/database_service.dart';
import 'package:lockout/theme/lockout_colors.dart';
import 'package:lockout/theme/theme_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'test_helpers.dart';

Future<void> _loadWithSetting(String? value) async {
  await wipeDatabaseAndReseed(DatabaseService.instance);
  if (value != null) {
    await DatabaseService.instance.saveSetting('theme_key', value);
  }
  ThemeController.instance.resetForTest();
  await ThemeController.instance.load();
}

/// Makes every write to `theme_key` fail, and only that key.
///
/// The same aborting-trigger technique `theme_picker_test.dart` and
/// `database_service_test.dart` use: it is the one way to produce what a
/// locked, read-only or full database does without mocking
/// `DatabaseService`, which is a singleton with no injection seam. Scoped to
/// one key so the seeding each `setUp` does still works, and dropped in a
/// teardown so it cannot follow the process into another suite.
Future<void> _failEveryThemeWrite() async {
  final database = await DatabaseService.instance.database;
  Future<void> drop() =>
      database.execute('DROP TRIGGER IF EXISTS test_fail_theme_key');
  await drop();
  addTearDown(drop);
  await database.execute(
    "CREATE TRIGGER test_fail_theme_key BEFORE INSERT ON user_settings "
    "WHEN NEW.key = 'theme_key' "
    "BEGIN SELECT RAISE(ABORT, 'rejected by test trigger'); END;",
  );
}

/// Stops `getSetting` resolving, by moving the table it reads out from under
/// it. A read failure has to stay loud, and no trigger fires on a SELECT, so
/// the table itself is renamed aside and put back in a teardown.
Future<void> _failEverySettingRead() async {
  final database = await DatabaseService.instance.database;
  await database
      .execute('ALTER TABLE user_settings RENAME TO user_settings_hidden');
  addTearDown(() => database
      .execute('ALTER TABLE user_settings_hidden RENAME TO user_settings'));
}

void main() {
  setUpAll(() {
    databaseFactory = databaseFactoryFfiNoIsolate;
    DatabaseService.testDatabasePath = inMemoryDatabasePath;
  });

  setUp(() async {
    await wipeDatabaseAndReseed(DatabaseService.instance);
    ThemeController.instance.resetForTest();
  });

  tearDown(() {
    ThemeController.readStoredChoice = ThemeController.defaultReadStoredChoice;
    ThemeController.instance.resetForTest();
  });

  group('migration keeps only the brightness', () {
    test('legacy three-part key keeps only brightness', () async {
      ThemeController.readStoredChoice = () async => 'dark|violet|expressive';
      await ThemeController.instance.load();
      expect(ThemeController.instance.brightnessChoice,
          LockoutBrightnessChoice.dark);
      expect(ThemeController.instance.themeMode, ThemeMode.dark);
    });

    test('pre-scheme legacy key maps to its brightness', () async {
      ThemeController.readStoredChoice = () async => 'paper';
      await ThemeController.instance.load();
      expect(ThemeController.instance.brightnessChoice,
          LockoutBrightnessChoice.light);
    });

    test('junk falls back to system', () async {
      ThemeController.readStoredChoice = () async => '???';
      await ThemeController.instance.load();
      expect(ThemeController.instance.brightnessChoice,
          LockoutBrightnessChoice.system);
    });

    test('a pre-Jinatra key still migrates in one hop', () async {
      await _loadWithSetting('mint_lab');
      expect(ThemeController.instance.brightnessChoice,
          LockoutBrightnessChoice.light);
    });

    test('a two-part key keeps its brightness', () async {
      await _loadWithSetting('dark|teal');
      expect(ThemeController.instance.brightnessChoice,
          LockoutBrightnessChoice.dark);
    });

    test('a junk value is rewritten, never cleared', () async {
      await _loadWithSetting('???');
      expect(await DatabaseService.instance.getSetting('theme_key'),
          'system|lime|tonal');
    });

    test('a migrated value is written back in the three-part form', () async {
      await _loadWithSetting('dark|violet|expressive');
      expect(await DatabaseService.instance.getSetting('theme_key'),
          'dark|lime|tonal');
    });
  });

  group('selectBrightness', () {
    test('persists then commits', () async {
      await _loadWithSetting(null);
      await ThemeController.instance
          .selectBrightness(LockoutBrightnessChoice.dark);
      expect(ThemeController.instance.brightnessChoice,
          LockoutBrightnessChoice.dark);
      expect(await DatabaseService.instance.getSetting('theme_key'),
          'dark|lime|tonal');
    });

    test('the last tap wins when a user changes their mind mid-write',
        () async {
      await _loadWithSetting(null);
      final first = ThemeController.instance
          .selectBrightness(LockoutBrightnessChoice.dark);
      final second = ThemeController.instance
          .selectBrightness(LockoutBrightnessChoice.light);
      await Future.wait([first, second]);
      expect(ThemeController.instance.brightnessChoice,
          LockoutBrightnessChoice.light);
    });

    test('a failed write leaves the brightness as stored', () async {
      await _loadWithSetting('light|lime|tonal');
      await _failEveryThemeWrite();
      await expectLater(
        ThemeController.instance.selectBrightness(LockoutBrightnessChoice.dark),
        throwsA(anything),
      );
      expect(ThemeController.instance.brightnessChoice,
          LockoutBrightnessChoice.light);
    });
  });

  group('themes', () {
    test('both themes are Soft Periwinkle at their own brightness', () {
      final light = ThemeController.instance.lightTheme;
      final dark = ThemeController.instance.darkTheme;
      expect(light.brightness, Brightness.light);
      expect(dark.brightness, Brightness.dark);
      expect(light.extension<LockoutColors>(), LockoutColors.light);
      expect(dark.extension<LockoutColors>(), LockoutColors.dark);
    });

    test('an explicit brightness pins themeMode', () async {
      await _loadWithSetting('light|lime|tonal');
      expect(ThemeController.instance.themeMode, ThemeMode.light);
    });
  });

  group('load() survives a write it cannot make', () {
    test('a migration whose write-back fails still applies the choice',
        () async {
      await DatabaseService.instance.saveSetting('theme_key', 'indigo');
      await _failEveryThemeWrite();
      ThemeController.instance.resetForTest();
      await expectLater(ThemeController.instance.load(), completes);
      expect(ThemeController.instance.brightnessChoice,
          LockoutBrightnessChoice.dark);
      expect(await DatabaseService.instance.getSetting('theme_key'), 'indigo');
    });

    test('a failed read escapes load()', () async {
      await _failEverySettingRead();
      ThemeController.instance.resetForTest();
      await expectLater(ThemeController.instance.load(), throwsA(anything));
    });
  });

  group('a boot whose settings read fails still boots', () {
    test('the failure is reported and the defaults stand', () async {
      await _failEverySettingRead();
      ThemeController.instance.resetForTest();
      expect(await loadSavedAppearance(), isFalse);
      expect(ThemeController.instance.brightnessChoice,
          LockoutBrightnessChoice.system);
    });

    testWidgets('the app states the failure instead of swallowing it',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: StartupNotice(
            appearanceUnreadable: true,
            child: Scaffold(body: SizedBox.shrink()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(StartupNotice.appearanceMessage), findsOneWidget);
    });
  });
}
