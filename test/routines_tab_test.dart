import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/models/models.dart';
import 'package:lockout/screens/routines_tab.dart';
import 'package:lockout/services/database_service.dart';
import 'package:lockout/widgets/pv/pv.dart';
import 'overhaul_test_support.dart';
import 'test_helpers.dart';

void main() {
  useTestDatabase();
  Future<void> seed({bool rest = false, bool exercise = false}) async {
    final db = DatabaseService.instance;
    await db.insertRoutine(
      Routine(
        id: 'r',
        name: 'My plan',
        schedulingMode: SchedulingMode.weekday,
        createdAt: '2026-01-01',
      ).toMap(),
    );
    await db.insertDay(
      TrainingDay(
        id: 'd',
        routineId: 'r',
        name: 'Upper body',
        tag: 'MON',
        orderIndex: 0,
        isRestDay: rest,
      ).toMap(),
    );
    if (exercise) {
      await db.insertExercise(
        ExerciseDef(
          id: 'e',
          dayId: 'd',
          name: 'Bench press',
          targetSets: 3,
          targetRepsMin: 8,
          targetRepsMax: 12,
        ).toMap(),
      );
    }
  }

  // The active plan's day now shows inline on the Training tab.
  Future<void> openDay(WidgetTester t) async {
    await pumpPage(t, RoutinesTab());
  }

  Finder pvField(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is PvField && w.label == label),
    matching: find.byType(TextField),
  );

  testWidgets('warm-up and finisher add actions survive their first item', (
    t,
  ) async {
    await seed();
    await openDay(t);
    for (final section in ['warm-up', 'finisher']) {
      await press(t, '+ Add $section');
      await t.enterText(pvField('Movement'), 'Test $section');
      await t.enterText(pvField('Amount'), '3 minutes');
      await press(t, 'Add');
      expect(find.text('Test $section'), findsOneWidget);
      expect(find.text('+ Add $section'), findsOneWidget);
    }
    expect(await DatabaseService.instance.getWarmupsForDay('d'), hasLength(1));
    expect(
      await DatabaseService.instance.getFinishersForDay('d'),
      hasLength(1),
    );
    expect(t.takeException(), isNull);
  });
  testWidgets('rest days offer recovery and editing without exercise actions', (
    t,
  ) async {
    await seed(rest: true);
    await openDay(t);
    expect(find.text('Recovery is part of the plan'), findsOneWidget);
    expect(find.text('+ Add exercises'), findsNothing);
    expect(find.text('+ Add warm-up'), findsNothing);
    expect(find.text('Start this day'), findsNothing);
    expect(find.text('Edit plan'), findsOneWidget);
  });
  testWidgets('exercise edits retain typed input on route rebuild and save', (
    t,
  ) async {
    await seed(exercise: true);
    await openDay(t);
    await press(t, 'Bench press');
    await t.enterText(pvField('Note'), 'Pause each rep');
    await t.enterText(pvField('Weight (kg)'), '72.5');
    await t.binding.setSurfaceSize(const Size(600, 2200));
    await t.pump();
    expect(find.text('Pause each rep'), findsOneWidget);
    await press(t, 'Save changes');
    final ex = (await DatabaseService.instance.getExercisesForDay('d')).single;
    expect(ex['note'], 'Pause each rep');
    expect(ex['target_weight_kg'], 72.5);
    expect(t.takeException(), isNull);
  });
  testWidgets('invalid repetition range keeps the editor and original record', (
    t,
  ) async {
    await seed(exercise: true);
    await openDay(t);
    await press(t, 'Bench press');
    await t.enterText(pvField('Min reps'), '20');
    await t.enterText(pvField('Max reps'), '5');
    await press(t, 'Save changes');
    expect(find.text('Edit exercise'), findsOneWidget);
    expect(
      (await DatabaseService.instance.getExercisesForDay(
        'd',
      )).single['target_reps_min'],
      8,
    );
  });
  testWidgets('removing an exercise refreshes the open day', (t) async {
    await seed(exercise: true);
    await openDay(t);
    await press(t, 'Bench press');
    await press(t, 'Remove exercise');
    expect(find.text('Bench press'), findsNothing);
    expect(find.text('+ Add exercises'), findsOneWidget);
    expect(await DatabaseService.instance.getExercisesForDay('d'), isEmpty);
  });
  testWidgets(
    'routine deletion requires confirmation and retains completed history',
    (t) async {
      await seed();
      await DatabaseService.instance.insertSessionLog(
        SessionLog(
          status: 'completed',
          id: 's',
          dayName: 'Past workout',
          dateStr: '2026-01-01',
          durationSeconds: 60,
          totalSets: 1,
          totalVolumeKg: 10,
        ).toMap(),
      );
      await pumpPage(t, RoutinesTab());
      Future<void> openDelete() async {
        await t.tap(find.byTooltip('Plan options for My plan'));
        await settle(t);
        await press(t, 'Delete');
      }

      await openDelete();
      expect(find.text('Delete routine?'), findsOneWidget);
      await press(t, 'Keep routine');
      expect(await DatabaseService.instance.getRoutines(), hasLength(1));
      await openDelete();
      await press(t, 'Delete');
      expect(await DatabaseService.instance.getRoutines(), isEmpty);
      expect(await DatabaseService.instance.getSessionLogs(), hasLength(1));
      expect(t.takeException(), isNull);
    },
  );
}
