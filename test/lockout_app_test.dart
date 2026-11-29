import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:lockout/main.dart';
import 'package:lockout/screens/main_screen.dart';
import 'package:lockout/services/database_service.dart';
import 'package:lockout/theme/lockout_colors.dart';
import 'package:lockout/theme/theme_controller.dart';
import 'package:lockout/widgets/pv/pv_nav_bar.dart';

import 'test_helpers.dart';
import 'package:lockout/services/profile_setup_service.dart';
import 'profile_setup_service_test.dart' show validProfile;

/// The only coverage `lib/main.dart` has.
///
/// `ThemeController` -> `ListenableBuilder` -> `MaterialApp` ->
/// `home: MainScreen()` is the single mechanism that makes the whole non-const
/// sweep worth anything: the
/// `// ignore: prefer_const_constructors_in_immutables` suppressions across
/// this codebase exist so that this chain can actually repaint the tree, and
/// nothing else pins the chain itself. Every other repaint test in the repo
/// pumps a screen directly under a bare `MaterialApp`, which bypasses
/// `LockoutApp` entirely — so deleting the `ListenableBuilder`, or putting
/// `const` back on `MainScreen` and its call site, would break nothing that
/// any other test could see.
///
/// `LockoutApp` itself stays a const-constructor exception: it builds no
/// theme-derived colour of its own, it only rebuilds what does.
void main() {
  setUpAll(() {
    databaseFactory = databaseFactoryFfiNoIsolate;
    DatabaseService.testDatabasePath = inMemoryDatabasePath;
  });

  setUp(() async {
    await wipeDatabaseAndReseed(DatabaseService.instance);
    await ProfileSetupService().complete(validProfile());
    ThemeController.instance.resetForTest();
    await ThemeController.instance.load();
  });

  // The shared serial runner reuses one process, so a selection left applied
  // here would follow every later suite into its own setUpAll.
  tearDown(() => ThemeController.instance.resetForTest());

  /// The colour tokens the nav bar resolves, read from inside the tree
  /// LockoutApp builds, so a skipped rebuild would leave the old ones.
  LockoutColors navColors(WidgetTester tester) =>
      LockoutColors.of(tester.element(find.byType(PvNavBar)));

  testWidgets('the app boots on the saved theme', (tester) async {
    await DatabaseService.instance.saveSetting('theme_key', 'dark|lime');
    ThemeController.instance.resetForTest();
    await ThemeController.instance.load();

    await tester.pumpWidget(const LockoutApp());
    await settle(tester);

    expect(find.byType(MainScreen), findsOneWidget);
    expect(find.byType(PvNavBar), findsOneWidget);
    expect(navColors(tester).canvas, LockoutColors.dark.canvas);
  });

  testWidgets('the colour tokens reach the widgets below MaterialApp',
      (tester) async {
    await tester.pumpWidget(const LockoutApp());
    await settle(tester);
    expect(navColors(tester).canvas, LockoutColors.light.canvas,
        reason: 'the fresh-install default follows the system, and the test '
            'binding reports a light platform brightness');
  });

  testWidgets('selecting a theme repaints the tree LockoutApp builds',
      (tester) async {
    await tester.pumpWidget(const LockoutApp());
    await settle(tester);
    expect(navColors(tester).canvas, LockoutColors.light.canvas);

    await ThemeController.instance
        .selectBrightness(LockoutBrightnessChoice.dark);
    await tester.pumpAndSettle();

    expect(navColors(tester).canvas, LockoutColors.dark.canvas);
  });

  testWidgets('a theme chosen while another route is on top has repainted '
      'HOME by the time the user is back on it', (tester) async {
    await tester.pumpWidget(const LockoutApp());
    await settle(tester);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator).last);
    navigator.push(MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Center(child: Text('on top'))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('on top'), findsOneWidget);

    await ThemeController.instance
        .selectBrightness(LockoutBrightnessChoice.dark);
    await tester.pumpAndSettle();

    navigator.pop();
    await tester.pumpAndSettle();
    await settle(tester);

    expect(find.byType(MainScreen), findsOneWidget);
    expect(navColors(tester).canvas, LockoutColors.dark.canvas);
  });

  testWidgets('a legacy palette key saved by the previous build still boots',
      (tester) async {
    await DatabaseService.instance.saveSetting('theme_key', 'carbon_lime');
    ThemeController.instance.resetForTest();
    await ThemeController.instance.load();

    await tester.pumpWidget(const LockoutApp());
    await settle(tester);

    // `carbon_lime` was a dark scheme; only its brightness survives now.
    expect(navColors(tester).canvas, LockoutColors.dark.canvas);
  });

  // The second pre-`runApp` await. `loadSavedAppearance` is guarded because
  // an unguarded await before `runApp` is a blank screen on every launch
  // with no widget alive to explain it; this one reaches the notification
  // plugin and has exactly the same shape. It is not hypothetical — the
  // plugin throws here, in this binding, for the same reason it throws on a
  // device whose platform channel is unavailable.
  //
  // Notifications are worth strictly less than booting: a lost reminder is
  // a lost reminder, a failed boot is the whole app. So this reports rather
  // than throws, and the reminder toggles in Settings already handle a
  // service that will not start.
  test('a notification plugin that will not start does not stop the boot',
      () async {
    expect(await initNotifications(), isFalse);
  });
}
