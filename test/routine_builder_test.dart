import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/models/models.dart';
import 'package:lockout/screens/plan_builder_screen.dart';
import 'package:lockout/screens/routines_tab.dart';
import 'package:lockout/services/database_service.dart';
import 'overhaul_test_support.dart';
import 'test_helpers.dart';

Future<void> _seedPlan() async {
  final db = DatabaseService.instance;
  await db.insertRoutine(
    Routine(
      id: 'r',
      name: 'My plan',
      schedulingMode: SchedulingMode.weekday,
      createdAt: '2026-11-15',
    ).toMap(),
  );
  await db.insertDay(
    TrainingDay(
      id: 'd',
      routineId: 'r',
      name: 'Upper body',
      tag: 'MON',
      orderIndex: 0,
    ).toMap(),
  );
  await db.insertExercise(
    ExerciseDef(
      id: 'e',
      dayId: 'd',
      name: 'Bench press',
      targetSets: 3,
      targetRepsMin: 8,
      targetRepsMax: 12,
      muscleGroup: 'Chest',
    ).toMap(),
  );
  await db.insertBodyLog({
    'id': 'b',
    'date_str': '2026-11-10',
    'weight_kg': 80.0,
  });
}

void main() {
  useTestDatabase();

  testWidgets('edit plan opens the one-screen builder with its exercises', (
    t,
  ) async {
    await _seedPlan();
    await pumpPage(t, RoutinesTab());
    await t.tap(find.text('Edit plan'));
    await settle(t);
    expect(find.byType(PlanBuilderScreen), findsOneWidget);
    expect(find.text('Edit plan'), findsOneWidget);
    expect(find.text('Bench press'), findsOneWidget);
    expect(find.text('8–12 reps'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('sets change from the builder and save in place', (t) async {
    await _seedPlan();
    await pumpPage(t, RoutinesTab());
    await t.tap(find.text('Edit plan'));
    await settle(t);
    await t.tap(find.bySemanticsLabel('More sets'));
    await settle(t);
    await t.tap(find.text('Save plan · 1 day'));
    await settle(t);
    final row = (await DatabaseService.instance.getExercisesForDay('d')).single;
    expect(row['id'], 'e');
    expect(row['target_sets'], 4);
    expect(find.byType(PlanBuilderScreen), findsNothing);
    expect(find.text('Chest · 4 × 8–12'), findsOneWidget);
  });

  testWidgets('changing sets keeps exercises in place on old data', (
    t,
  ) async {
    await _seedPlan();
    // Plans saved before v2 have every order_index at 0, so order falls back
    // to rowid. A replace would give the edited row a new rowid.
    await DatabaseService.instance.insertExercise(
      ExerciseDef(
        id: 'f',
        dayId: 'd',
        name: 'Row',
        targetSets: 3,
        targetRepsMin: 8,
        targetRepsMax: 12,
      ).toMap(),
    );
    await pumpPage(t, RoutinesTab());
    await t.tap(find.text('Edit plan'));
    await settle(t);
    await t.tap(find.bySemanticsLabel('More sets').first);
    await settle(t);
    await t.tap(find.text('Save plan · 1 day'));
    await settle(t);
    final rows = await DatabaseService.instance.getExercisesForDay('d');
    expect(rows.map((r) => r['id']), ['e', 'f']);
    expect(rows.first['target_sets'], 4);
  });

  test('editing an exercise keeps its place on old data', () async {
    await _seedPlan();
    final db = DatabaseService.instance;
    await db.insertExercise(
      ExerciseDef(
        id: 'f',
        dayId: 'd',
        name: 'Row',
        targetSets: 3,
        targetRepsMin: 8,
        targetRepsMax: 12,
      ).toMap(),
    );
    final first = ExerciseDef.fromMap((await db.getExercisesForDay('d')).first);
    await db.updateExercise(first.copyWith(targetRepsMax: 15).toMap());
    final rows = await db.getExercisesForDay('d');
    expect(rows.map((r) => r['id']), ['e', 'f']);
    expect(rows.first['target_reps_max'], 15);
  });

  testWidgets('new plan opens an empty builder and saves a template', (
    t,
  ) async {
    await pumpPage(t, RoutinesTab());
    await t.tap(find.text('New plan'));
    await settle(t);
    expect(find.text('New plan'), findsWidgets);
    await t.tap(find.text('Push / Pull / Legs'));
    await settle(t);
    final save = find.textContaining('Save plan · ');
    await t.tap(save);
    await settle(t);
    expect(find.byType(PlanBuilderScreen), findsNothing);
    expect(await DatabaseService.instance.getRoutines(), hasLength(1));
    expect(t.takeException(), isNull);
  });
}
