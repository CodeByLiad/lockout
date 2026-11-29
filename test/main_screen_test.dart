import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:lockout/models/models.dart';
import 'package:lockout/screens/food_tab.dart';
import 'package:lockout/screens/main_screen.dart';
import 'package:lockout/screens/profile_tab.dart';
import 'package:lockout/screens/progress_tab.dart';
import 'package:lockout/screens/routines_tab.dart';
import 'package:lockout/screens/settings_screen.dart';
import 'package:lockout/screens/today_tab.dart';
import 'package:lockout/services/database_service.dart';
import 'package:lockout/widgets/house/nv_app_navigation.dart';
import 'package:lockout/widgets/pv/pv_nav_bar.dart';

import 'test_helpers.dart';

/// Every tab shows a `CircularProgressIndicator` (indeterminate: its
/// `AnimationController` repeats forever) while its own data loads.
/// `pumpAndSettle` never terminates against an indeterminate animation — it
/// keeps pumping as long as a frame is scheduled, which a repeating
/// controller always does — so this drives frames with a bounded loop of
/// timed `pump()` calls instead, long enough for the real (fast) sqflite
/// reads behind each tab's loading state to resolve.
Future<void> _settle(WidgetTester tester, {int maxPumps = 20}) async {
  for (var i = 0; i < maxPumps; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// `MainScreen._screens` now maps every `NavTab` to a screen through a Dart
/// 3 switch *expression*, which the compiler rejects if a case is missing —
/// the enum-keyed alternative to the runtime `StateError` default this
/// replaced. This test is the belt to that compile-time brace: it drives the
/// real widget end to end, tapping through every currently-visible tab in
/// both the food-enabled and food-disabled configurations, so a regression
/// (e.g. someone reintroducing a stringly-typed fallback) would still fail
/// here instead of only on a device.
void main() {
  setUpAll(() {
    // `testWidgets`' fake-async zone never lets a *file-backed* sqflite
    // database finish opening in this environment — confirmed by isolating
    // the call: the identical `openDatabase` resolves instantly under a
    // plain `test()` (every other DB-backed suite in this repo uses one),
    // and resolves instantly here too once given an in-memory path instead.
    // `databaseFactoryFfiNoIsolate` avoids a second, unrelated hang from the
    // default factory's background-isolate round trip inside that same zone.
    databaseFactory = databaseFactoryFfiNoIsolate;
    DatabaseService.testDatabasePath = inMemoryDatabasePath;
  });

  setUp(() async {
    await wipeDatabaseAndReseed(DatabaseService.instance);
  });

  testWidgets(
    'every visible tab (food enabled) resolves to a screen instead of '
    'throwing StateError',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(theme: lockoutTestTheme(), home: MainScreen()),
      );
      await _settle(tester);

      for (final tab in NvAppNavigation.visibleTabs(foodTabEnabled: true)) {
        // Scoped to BottomNav: the destination screen's own body can contain
        // the same label text (e.g. a "ROUTINES" section header), and
        // IndexedStack keeps every tab's widgets in the tree even when
        // Offstage, so an unscoped `find.text` becomes ambiguous once more
        // than one tab has been visited.
        await tester.tap(_navLabel(tab.label));
        await _settle(tester);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'every visible tab (food disabled) resolves to a screen instead of '
    'throwing StateError',
    (tester) async {
      await DatabaseService.instance.saveSetting('food_tab_enabled', 'false');

      await tester.pumpWidget(
        MaterialApp(theme: lockoutTestTheme(), home: MainScreen()),
      );
      await _settle(tester);

      final tabs = NvAppNavigation.visibleTabs(foodTabEnabled: false);
      expect(tabs.map((t) => t.id), isNot(contains('food')));

      for (final tab in tabs) {
        await tester.tap(_navLabel(tab.label));
        await _settle(tester);
        expect(tester.takeException(), isNull);
      }
    },
  );

  // Second-round review, Finding 4: `showUndoBanner`'s `Positioned(bottom:
  // 24)` only cleared the screen edge, not this app's own `BottomNav` — at
  // 390 wide the reviewer measured the bar at y 1515..1600 and the banner's
  // text at y 1527..1561, sitting directly on top of it (and everything it
  // labels) for the whole 5s undo window. `BodyTab` is exercised here
  // specifically, inside the real `MainScreen`/`BottomNav` this only shows
  // up in — `body_tab_test.dart` pumps `BodyTab` standalone, with no bottom
  // nav present to overlap in the first place.
  testWidgets('the UNDO banner clears the bottom navigation bar instead of '
      'painting over it', (tester) async {
    await DatabaseService.instance.insertBodyLog(
      BodyEntry(id: 'a', dateStr: '2026-09-01', weightKg: 80.0).toMap(),
    );

    await tester.binding.setSurfaceSize(const Size(390, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(theme: lockoutTestTheme(), home: MainScreen()),
    );
    await _settle(tester);

    // Body now lives inside Progress, which opens on its Weight segment.
    await tester.tap(_navLabel('Progress'));
    await _settle(tester);

    await tester.tap(find.text('Measurements'));
    await _settle(tester);
    await tester.ensureVisible(find.byTooltip('Delete entry').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete_outline_rounded).first);
    await tester.pumpAndSettle();
    await _settle(tester);

    await tester.pageBack();
    await _settle(tester);
    expect(find.text('Undo'), findsOneWidget);
    final bannerBottom = tester.getBottomLeft(find.text('Undo')).dy;
    final navTop = tester.getTopLeft(find.byType(PvNavBar)).dy;
    expect(
      bannerBottom,
      lessThanOrEqualTo(navTop),
      reason: 'the banner must sit above the bottom nav, not over it',
    );

    // Flush the banner's 5s auto-dismiss Timer so none is left pending when
    // the test ends.
    await tester.pump(const Duration(seconds: 6));
  });

  // MainScreen dropped its global AppBar in the five-tab restructure, which
  // means every tab is now responsible for its own top inset. On an
  // edge-to-edge window (the QA device is API 36) a tab without one paints
  // its header under the status bar — caught on the emulator, where the
  // Workout tab's "+ NEW" button sat beneath the clock and swallowed taps.
  testWidgets('no tab paints its header under the status bar', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    tester.view.padding = const FakeViewPadding(top: 144, bottom: 144);
    tester.view.viewPadding = const FakeViewPadding(top: 144, bottom: 144);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(theme: lockoutTestTheme(), home: MainScreen()),
    );
    await _settle(tester);

    const statusBar = 144.0 / 3.0; // logical pixels

    for (final tab in NvAppNavigation.visibleTabs(foodTabEnabled: true)) {
      await tester.tap(_navLabel(tab.label));
      await _settle(tester);

      // The topmost piece of text this tab renders must clear the status bar.
      final texts = find.byType(Text).evaluate().toList();
      expect(texts, isNotEmpty, reason: '${tab.id} rendered no text');

      var highest = double.infinity;
      String? highestLabel;
      for (final element in texts) {
        final box = element.renderObject as RenderBox?;
        if (box == null || !box.hasSize || box.size.isEmpty) continue;
        final top = box.localToGlobal(Offset.zero).dy;
        if (top < highest) {
          highest = top;
          highestLabel = (element.widget as Text).data;
        }
      }

      expect(
        highest,
        greaterThanOrEqualTo(statusBar),
        reason:
            '${tab.id}: "$highestLabel" starts at $highest, inside the '
            '${statusBar}dp status bar',
      );
    }
  });

  // `IndexedStack` keeps every tab mounted — that is why an in-progress live
  // session survives a trip to another tab — but it installs no `TickerMode`,
  // so an off-screen tab's `AnimationController`s keep running. Measured at
  // HEAD: inside an unselected child the wave phase of `NvWavyProgress`
  // advanced 0.0067 -> 0.2567 over 600ms with a transient frame callback
  // still registered. During a live workout, the longest screen-on period
  // this app has, that is up to two 60Hz repaint loops driving a widget
  // nobody can see.
  //
  // Asserted through `TickerMode.getValuesNotifier` rather than through any
  // one animated widget: that notifier is the exact object every `Ticker`
  // created by `TickerProviderStateMixin` subscribes to (see
  // `ticker_provider.dart`, `_updateTicker`), so `enabled == false` means
  // every ticker in that subtree is muted — including the ones a tab has
  // not grown yet.
  testWidgets('tickers are muted on every unselected tab', (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: lockoutTestTheme(), home: MainScreen()),
    );
    await _settle(tester);

    const screens = <String, Type>{
      'home': TodayTab,
      'workout': RoutinesTab,
      'progress': ProgressTab,
      'food': FoodTab,
      'profile': ProfileTab,
    };

    final tabs = NvAppNavigation.visibleTabs(foodTabEnabled: true);
    for (final selected in tabs) {
      await tester.tap(_navLabel(selected.label));
      await _settle(tester);

      for (final other in tabs) {
        // `skipOffstage: false`: an unselected `IndexedStack` child is built
        // and mounted but not painted, and those are exactly the children
        // this test is about.
        final element = tester.element(
          find.byType(screens[other.id]!, skipOffstage: false),
        );
        expect(
          TickerMode.getValuesNotifier(element).value.enabled,
          other.id == selected.id,
          reason:
              'with ${selected.id} selected, ${other.id} reports its '
              'tickers ${other.id == selected.id ? 'muted' : 'running'}',
        );
      }
    }
  });

  // `SettingsBody`'s own `AbsorbPointer` stops at the body it owns, and
  // `BottomNav` is a sibling of that body one level up here — so until this
  // lock existed a user could switch tabs mid-import and land on a tab
  // reading a half-restored database. The other half of this contract (that
  // an import actually raises the lock) is pinned in
  // `settings_restyle_test.dart`.
  testWidgets('the bottom nav is inert while a destructive import is in '
      'flight', (tester) async {
    addTearDown(() => SettingsBody.importInFlight.value = false);

    await tester.pumpWidget(
      MaterialApp(theme: lockoutTestTheme(), home: MainScreen()),
    );
    await _settle(tester);

    SettingsBody.importInFlight.value = true;
    await tester.pump();

    // `warnIfMissed: false` is the point of the test, not a workaround: the
    // tap reaches the bar's pixels and no handler, which is what a lock is.
    await tester.tap(_navLabel('Training'), warnIfMissed: false);
    await _settle(tester);

    expect(
      find.byType(PvNavBar),
      findsOneWidget,
      reason: 'the bar stays visible; it is locked, not removed',
    );
    expect(
      tester.widget<PvNavBar>(find.byType(PvNavBar)).currentIndex,
      0,
      reason:
          'a tab switch mid-import lands the user on a tab reading a '
          'half-restored database',
    );

    // And the lock lifts with the import rather than outliving it.
    SettingsBody.importInFlight.value = false;
    await tester.pump();
    await tester.tap(_navLabel('Training'));
    await _settle(tester);

    expect(
      tester.widget<PvNavBar>(find.byType(PvNavBar)).currentIndex,
      isNot(0),
    );
  });
}

/// The nav bar's copy of [label], not any other widget's — see the note
/// above the loop that uses this.
Finder _navLabel(String label) => find.descendant(
      of: find.byType(PvNavBar),
      matching: find.bySemanticsLabel(label),
    );
