import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/services/database_service.dart';
import 'package:lockout/theme/theme_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'test_helpers.dart';

void main() {
  setUpAll(() {
    // Not sqfliteFfiInit()/databaseFactoryFfi: the isolate factory arms a
    // 10s sqflite timeout inside fake_async that a bounded `settle` never
    // cancels, and this suite previously hung for ten minutes on exactly
    // that. Every other suite in the repo uses the no-isolate factory
    // against an in-memory database for the same reason.
    databaseFactory = databaseFactoryFfiNoIsolate;
    DatabaseService.testDatabasePath = inMemoryDatabasePath;
  });

  setUp(() async {
    await wipeDatabaseAndReseed(DatabaseService.instance);
    ThemeController.instance.resetForTest();
    await ThemeController.instance.load();
  });

  // The serial runner reuses one process across every suite (see
  // `lockout_app_test.dart:44`), so whatever this suite last selected would
  // otherwise leak into the next one to run.
  tearDown(() => ThemeController.instance.resetForTest());

  /// Pumps the picker with semantics switched on, and hands back the handle
  /// the test body has to dispose.
  ///
  /// An accent swatch is a colour and a shape with no visible text, so the
  /// accent half of this suite addresses it the only way a screen-reader
  /// user can — by its semantics label, and `find.bySemanticsLabel` throws
  /// unless a semantics handle is open.
  ///
  /// `addTearDown(handle.dispose)` does not work here: `WidgetTester`
  /// verifies that every handle was disposed *before* it runs tear-downs, so
  /// the disposal has to happen inside the body.
  Future<SemanticsHandle> pumpPicker(WidgetTester tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(hostedProfileTab());
    await settle(tester);
    return handle;
  }

  testWidgets('the picker offers all three brightness choices', (tester) async {
    final semantics = await pumpPicker(tester);

    expect(find.text('System'), findsOneWidget);
    expect(find.text('Light'), findsOneWidget);
    expect(find.text('Dark'), findsOneWidget);

    semantics.dispose();
  });

  testWidgets('gold is not offered, it belongs to another app', (tester) async {
    final semantics = await pumpPicker(tester);
    expect(find.text('Gold'), findsNothing);

    semantics.dispose();
  });

  testWidgets('there is no wallpaper-colours control', (tester) async {
    final semantics = await pumpPicker(tester);
    expect(find.textContaining('wallpaper'), findsNothing);
    expect(find.textContaining('Dynamic'), findsNothing);
    // Material You went with the `dynamic_color` dependency: the house
    // system forbids wallpaper-derived colour.
    expect(find.text('Match my phone'), findsNothing);

    semantics.dispose();
  });

  testWidgets('no string in settings says LIAD', (tester) async {
    final semantics = await pumpPicker(tester);
    expect(find.textContaining('LIAD'), findsNothing);

    semantics.dispose();
  });

  testWidgets(
    'a brightness tap that fails to persist warns rather than throwing',
    (tester) async {
      final database = await DatabaseService.instance.database;
      Future<void> dropTrigger() =>
          database.execute('DROP TRIGGER IF EXISTS test_fail_theme_key');
      await dropTrigger();
      addTearDown(dropTrigger);
      await database.execute(
        "CREATE TRIGGER test_fail_theme_key BEFORE INSERT ON user_settings "
        "WHEN NEW.key = 'theme_key' "
        "BEGIN SELECT RAISE(ABORT, 'rejected by test trigger'); END;",
      );

      final semantics = await pumpPicker(tester);

      await tester.tap(find.text('Dark'));
      await settle(tester);

      expect(tester.takeException(), isNull);
      expect(find.text('Could not apply the theme.'), findsOneWidget);

      semantics.dispose();
    },
  );

}
