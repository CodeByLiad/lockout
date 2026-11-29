import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:lockout/models/models.dart';
import 'package:lockout/screens/plan_builder_screen.dart';
import 'package:lockout/screens/routines_tab.dart';
import 'package:lockout/services/database_service.dart';
import 'test_helpers.dart';

void main() {
  setUpAll(() {
    databaseFactory = databaseFactoryFfiNoIsolate;
    DatabaseService.testDatabasePath = inMemoryDatabasePath;
  });
  setUp(() => wipeDatabaseAndReseed(DatabaseService.instance));
  testWidgets('an empty plan opens the builder and can save its first day', (
    tester,
  ) async {
    await DatabaseService.instance.insertRoutine(
      Routine(
        id: 'r',
        name: 'My plan',
        schedulingMode: SchedulingMode.weekday,
        createdAt: '2026-11-03',
      ).toMap(),
    );
    await tester.binding.setSurfaceSize(const Size(600, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(theme: lockoutTestTheme(), home: RoutinesTab()),
    );
    await settle(tester);
    expect(find.text('Your plans'), findsOneWidget);
    await tester.tap(find.text('Edit plan').first);
    await settle(tester);
    expect(find.byType(PlanBuilderScreen), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Monday'));
    await settle(tester);
    await tester.enterText(
      find.widgetWithText(TextField, 'Name this day'),
      'Upper body',
    );
    await tester.tap(find.text('Save plan · 1 day'));
    await settle(tester);
    expect(
      (await DatabaseService.instance.getDaysForRoutine('r')).single['name'],
      'Upper body',
    );
    expect(find.textContaining('Upper body'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
  testWidgets('several exercises can be added to a day in one selection', (
    tester,
  ) async {
    await DatabaseService.instance.insertRoutine(
      Routine(
        id: 'r',
        name: 'My plan',
        schedulingMode: SchedulingMode.weekday,
        createdAt: '2026-11-03',
      ).toMap(),
    );
    await DatabaseService.instance.insertDay(
      TrainingDay(
        id: 'd',
        routineId: 'r',
        name: 'Upper body',
        tag: 'MON',
        orderIndex: 0,
      ).toMap(),
    );
    await tester.binding.setSurfaceSize(const Size(600, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(theme: lockoutTestTheme(), home: RoutinesTab()),
    );
    await settle(tester);
    await tester.ensureVisible(find.text('+ Add exercises'));
    await settle(tester);
    await tester.tap(find.text('+ Add exercises'));
    await settle(tester);
    await tester.tap(find.text('Barbell Bench Press'));
    await settle(tester);
    await tester.scrollUntilVisible(
      find.text('Incline Dumbbell Press'),
      150,
      scrollable: find.byType(Scrollable).last,
    );
    await settle(tester);
    await tester.tap(find.text('Incline Dumbbell Press'));
    await settle(tester);
    await tester.tap(find.text('Add 2 exercises'));
    await settle(tester);
    final exercises = await DatabaseService.instance.getExercisesForDay('d');
    expect(exercises, hasLength(2));
    expect(
      exercises.map((e) => e['name']),
      containsAll(['Barbell Bench Press', 'Incline Dumbbell Press']),
    );
  });
}
