import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/screens/today_tab.dart';
import 'overhaul_test_support.dart';
import 'test_helpers.dart';

void main() {
  useTestDatabase();

  Future<void> start(WidgetTester t, {DateTime Function()? clock}) async {
    await seedWeekdayPlanWithToday('Chest & Back', exercises: 2, sets: 4);
    await pumpPage(t, TodayTab(clock: clock ?? DateTime.now));
    await press(t, 'Start workout');
  }

  testWidgets('rest card appears after a set and goes on Skip', (t) async {
    await start(t);
    expect(find.text('Skip'), findsNothing);
    await t.tap(find.byKey(const ValueKey('set-complete-0-0')));
    await t.pump();
    expect(find.text('Rest · 01:00'), findsOneWidget);
    await t.tap(find.text('Skip'));
    await t.pump();
    expect(find.textContaining('Rest ·'), findsNothing);
  });

  testWidgets('+30s extends the remaining rest by 30 seconds', (t) async {
    final now = DateTime.now();
    await start(t, clock: () => now);
    await t.tap(find.byKey(const ValueKey('set-complete-0-0')));
    await t.pump();
    expect(find.text('Rest · 01:00'), findsOneWidget);
    await t.tap(find.text('+30s'));
    await t.pump();
    expect(find.text('Rest · 01:30'), findsOneWidget);
  });

  testWidgets('check semantics flip from mark to done', (t) async {
    await start(t);
    expect(find.bySemanticsLabel('Mark set 1 done'), findsWidgets);
    await t.tap(find.byKey(const ValueKey('set-complete-0-0')));
    await t.pump();
    expect(find.bySemanticsLabel('Set 1 done'), findsOneWidget);
  });

  testWidgets('header shows position, elapsed clock and Finish', (t) async {
    final now = DateTime.now();
    await start(t, clock: () => now);
    expect(find.text('Chest & Back · 1 of 2'), findsOneWidget);
    expect(find.text('00:00'), findsOneWidget);
    expect(find.text('Finish'), findsOneWidget);
    expect(find.text('Up next'), findsOneWidget);
  });

  testWidgets('no overflow at 360dp and 1.5x text during a session', (
    t,
  ) async {
    await seedWeekdayPlanWithToday('Chest & Back', exercises: 2, sets: 4);
    await pumpAtNarrowLargeText(t, TodayTab());
    await t.ensureVisible(find.text('Start workout'));
    await t.tap(find.text('Start workout'));
    await settle(t);
    await t.tap(find.byKey(const ValueKey('set-complete-0-0')));
    await t.pump();
    expect(t.takeException(), isNull);
  });
}
