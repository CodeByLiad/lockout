import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/screens/plan_builder_screen.dart';
import 'package:lockout/services/database_service.dart';
import 'overhaul_test_support.dart';
import 'test_helpers.dart';

void main() {
  useTestDatabase();

  Future<void> openBuilder(WidgetTester t, {String? routineId}) async {
    await pumpPage(
      t,
      Builder(
        builder: (c) => TextButton(
          onPressed: () => Navigator.push<String>(
            c,
            MaterialPageRoute(
              builder: (_) => PlanBuilderScreen(routineId: routineId),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await settle(t);
  }

  Semantics saveSemantics(WidgetTester t) => t.widget<Semantics>(
    find.byWidgetPredicate(
      (w) =>
          w is Semantics && (w.properties.label ?? '').startsWith('Save plan'),
    ),
  );

  testWidgets('save stays disabled until name and a day exist', (t) async {
    await openBuilder(t);
    expect(saveSemantics(t).properties.enabled, isFalse);
    expect(find.text('Add a name and at least one day'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'Five day');
    await t.tap(find.bySemanticsLabel('Sunday'));
    await settle(t);
    expect(saveSemantics(t).properties.enabled, isTrue);
    expect(saveSemantics(t).properties.label, 'Save plan · 1 day');
  });

  testWidgets('building a plan in one screen saves days and exercises', (
    t,
  ) async {
    await openBuilder(t);
    await t.enterText(find.byType(TextField).first, 'Five day');
    await t.tap(find.bySemanticsLabel('Sunday'));
    await settle(t);
    await t.enterText(
      find.widgetWithText(TextField, 'Name this day'),
      'Chest & Back',
    );
    await t.tap(find.text('+ Add exercises'));
    await settle(t);
    await t.tap(find.text('Barbell Bench Press'));
    await settle(t);
    await t.tap(find.text('Add 1 exercise'));
    await settle(t);
    await t.tap(find.bySemanticsLabel('More sets'));
    await settle(t);
    await t.tap(find.text('Save plan · 1 day'));
    await settle(t);
    final routines = await DatabaseService.instance.getRoutines();
    final plan = routines.firstWhere((r) => r['name'] == 'Five day');
    final days = await DatabaseService.instance.getDaysForRoutine(
      plan['id'] as String,
    );
    expect(days.single['name'], 'Chest & Back');
    expect(days.single['tag'], 'SUN');
    final ex = await DatabaseService.instance.getExercisesForDay(
      days.single['id'] as String,
    );
    expect(ex.single['name'], 'Barbell Bench Press');
    expect(find.byType(PlanBuilderScreen), findsNothing);
  });

  testWidgets('any order schedule saves rotating days', (t) async {
    await openBuilder(t);
    await t.enterText(find.byType(TextField).first, 'Cycle');
    await t.tap(find.text('Any order'));
    await settle(t);
    await t.tap(find.text('+ Add day'));
    await settle(t);
    await t.tap(find.text('Save plan · 1 day'));
    await settle(t);
    final plan = (await DatabaseService.instance.getRoutines()).firstWhere(
      (r) => r['name'] == 'Cycle',
    );
    expect(plan['scheduling_mode'], 'ROTATING');
    expect(
      await DatabaseService.instance.getDaysForRoutine(plan['id'] as String),
      hasLength(1),
    );
  });

  testWidgets(
    'closing with changes asks before discarding and writes nothing',
    (t) async {
      final before = (await DatabaseService.instance.getRoutines()).length;
      await openBuilder(t);
      await t.enterText(find.byType(TextField).first, 'Temp');
      await settle(t);
      await t.tap(find.bySemanticsLabel('Close without saving'));
      await settle(t);
      expect(find.text('Discard this plan?'), findsOneWidget);
      await t.tap(find.text('Discard'));
      await settle(t);
      expect(find.byType(PlanBuilderScreen), findsNothing);
      expect((await DatabaseService.instance.getRoutines()).length, before);
    },
  );

  testWidgets('closing without changes pops straight away', (t) async {
    await openBuilder(t);
    await t.tap(find.bySemanticsLabel('Close without saving'));
    await settle(t);
    expect(find.text('Discard this plan?'), findsNothing);
    expect(find.byType(PlanBuilderScreen), findsNothing);
  });

  testWidgets('editing keeps exercise order and ids', (t) async {
    final id = await seedPlanWithTwoExercises();
    await openBuilder(t, routineId: id);
    expect(find.text('Edit plan'), findsOneWidget);
    expect(find.text('Barbell Bench Press'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('More sets').first);
    await settle(t);
    await t.tap(find.text('Save plan · 1 day'));
    await settle(t);
    final day = (await DatabaseService.instance.getDaysForRoutine(id)).single;
    final ex = await DatabaseService.instance.getExercisesForDay(
      day['id'] as String,
    );
    expect(ex.map((e) => e['id']), ['seed-e0', 'seed-e1']);
    expect(ex.first['target_sets'], 5);
  });

  testWidgets('no overflow at 360dp and 1.5x text', (t) async {
    await t.binding.setSurfaceSize(const Size(360, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        theme: lockoutTestTheme(),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 1600),
            textScaler: TextScaler.linear(1.5),
          ),
          child: PlanBuilderScreen(routineId: await seedPlanWithTwoExercises()),
        ),
      ),
    );
    await settle(t);
    await t.tap(find.bySemanticsLabel('Saturday'));
    await settle(t);
    expect(t.takeException(), isNull);
  });

  testWidgets('schedule chips hug their labels instead of filling the row', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(412, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await pumpPage(t, const PlanBuilderScreen());
    await settle(t);
    final weekdays = t.getRect(find.text('Weekdays'));
    final anyOrder = t.getRect(find.text('Any order'));
    expect(weekdays.width, lessThan(120));
    expect(anyOrder.top, weekdays.top, reason: 'both chips share one line');
  });
}
