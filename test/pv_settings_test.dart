import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/screens/settings_hub.dart';
import 'package:lockout/screens/settings_screen.dart';
import 'package:lockout/services/database_service.dart';
import 'package:lockout/services/profile_setup_service.dart';
import 'package:lockout/theme/theme_controller.dart';
import 'overhaul_test_support.dart';
import 'profile_setup_service_test.dart' show validProfile;
import 'test_helpers.dart';

void main() {
  useTestDatabase();
  setUp(() => ThemeController.instance.resetForTest());
  tearDown(() => ThemeController.instance.resetForTest());

  testWidgets('tapping Dark switches the app to dark and persists it', (
    t,
  ) async {
    await pumpPage(t, SettingsHub(onSettingsUpdated: () {}));
    await settle(t);
    await t.tap(find.text('Dark'));
    await settle(t);
    expect(ThemeController.instance.themeMode, ThemeMode.dark);
    expect(
      await DatabaseService.instance.getSetting('theme_key'),
      startsWith('dark|'),
    );
  });

  testWidgets('no accent or style controls exist', (t) async {
    await pumpPage(t, SettingsHub(onSettingsUpdated: () {}));
    await settle(t);
    expect(find.text('Accent'), findsNothing);
    expect(find.text('Style'), findsNothing);
    await pumpPage(t, SettingsBody(onSettingsUpdated: () {}));
    await settle(t);
    expect(find.text('Accent'), findsNothing);
    expect(find.text('Style'), findsNothing);
    expect(find.text('Dark'), findsOneWidget);
  });

  testWidgets('the profile card shows the saved name and opens the editor', (
    t,
  ) async {
    await ProfileSetupService().complete(
      validProfile(changes: const {'name': 'Liad'}),
    );
    await pumpPage(t, SettingsHub(onSettingsUpdated: () {}));
    await settle(t);
    expect(find.text('Liad'), findsOneWidget);
    expect(find.text('L'), findsOneWidget);
    await press(t, 'Edit');
    expect(find.text('Check your details'), findsOneWidget);
  });

  testWidgets('backup and restore and about stay reachable', (t) async {
    await pumpPage(t, SettingsHub(onSettingsUpdated: () {}));
    await settle(t);
    expect(find.text('About & credits'), findsOneWidget);
    expect(find.text('Offline. No account needed.'), findsOneWidget);
    await press(t, 'Backup & restore');
    expect(find.byType(SettingsBody), findsOneWidget);
    expect(find.text('Backup & restore'), findsWidgets);
  });

  testWidgets('settings fits 360dp at 1.5x text', (t) async {
    await t.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        theme: lockoutTestTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.5),
          ),
          child: child!,
        ),
        home: SettingsHub(onSettingsUpdated: () {}),
      ),
    );
    await settle(t);
    expect(t.takeException(), isNull);
    await t.scrollUntilVisible(find.text('Offline. No account needed.'), 200);
    expect(t.takeException(), isNull);
  });
}
