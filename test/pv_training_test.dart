import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/screens/exercise_player_screen.dart';
import 'package:lockout/screens/plan_builder_screen.dart';
import 'package:lockout/screens/routines_tab.dart';
import 'package:lockout/services/database_service.dart';
import 'package:lockout/services/plan_repository.dart';
import 'package:lockout/services/schedule_service.dart';
import 'package:lockout/widgets/pv/pv.dart';
import 'overhaul_test_support.dart';
import 'test_helpers.dart';

void main() {
  useTestDatabase();

  Future<void> seedActive() async {
    final id = await seedPlanWithTwoExercises();
    await DatabaseService.instance.setActiveRoutine(id);
  }

  testWidgets('active plan hero lists Saturday to Friday chips', (t) async {
    await seedActive();
    await pumpPage(t, RoutinesTab());
    expect(find.text('Active plan'), findsWidgets);
    expect(find.text('Seed plan'), findsWidgets);
    expect(find.text('1 training day · 2 exercises'), findsOneWidget);
    for (final d in ['Sat', 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri']) {
      expect(find.text(d), findsOneWidget);
    }
    expect(find.text('Rest'), findsNWidgets(6));
  });

  testWidgets('the week chips stay on one row at phone width', (t) async {
    await t.binding.setSurfaceSize(const Size(412, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await seedActive();
    await pumpPage(t, RoutinesTab());
    final satTop = t.getTopLeft(find.text('Sat')).dy;
    expect(t.getTopLeft(find.text('Fri')).dy, satTop);
    expect(t.takeException(), isNull);
  });

  testWidgets('selected day lists its exercises with targets and rest', (
    t,
  ) async {
    await seedActive();
    await pumpPage(t, RoutinesTab());
    expect(find.text('Sunday · Chest & Back'), findsOneWidget);
    expect(find.text('Barbell Bench Press'), findsOneWidget);
    expect(find.text('Chest · 4 × 6–10'), findsOneWidget);
    expect(find.text('60s rest'), findsNWidgets(2));
  });

  testWidgets('tapping a cover opens the player', (t) async {
    await seedActive();
    await pumpPage(t, RoutinesTab());
    await t.tap(find.byType(PvExerciseCover).first);
    await settle(t);
    final player = t.widget<ExercisePlayerScreen>(
      find.byType(ExercisePlayerScreen),
    );
    expect(player.exerciseName, 'Barbell Bench Press');
    expect(player.sets, 4);
    expect(player.repsMin, 6);
    expect(player.repsMax, 10);
    expect(player.restS, 60);
  });

  testWidgets('start this day hands the day to the caller', (t) async {
    await seedActive();
    ScheduledDay? started;
    await pumpPage(t, RoutinesTab(onStartDay: (d) => started = d));
    await t.tap(find.text('Start this day'));
    await settle(t);
    expect(started?.day.id, 'seed-d0');
    expect(started?.exercises, hasLength(2));
  });

  testWidgets('new plan opens the builder', (t) async {
    await seedActive();
    await pumpPage(t, RoutinesTab());
    await t.tap(find.text('New plan'));
    await settle(t);
    expect(find.byType(PlanBuilderScreen), findsOneWidget);
  });

  testWidgets('deleting a plan removes its rows but keeps history', (t) async {
    final id = await seedPlanWithTwoExercises();
    await seedCompletedSession(routineId: id);
    await PlanRepository().delete(id);
    expect(await DatabaseService.instance.getDaysForRoutine(id), isEmpty);
    final d = await DatabaseService.instance.database;
    expect(
      await d.query('exercises', where: 'day_id = ?', whereArgs: ['seed-d0']),
      isEmpty,
    );
    expect(
      await d.query('session_logs', where: 'routine_id = ?', whereArgs: [id]),
      hasLength(1),
    );
  });

  testWidgets('empty state offers to build a plan', (t) async {
    await clearAllRoutines();
    await pumpPage(t, RoutinesTab());
    expect(find.text('No plan yet'), findsOneWidget);
    expect(find.text('Build your first plan'), findsOneWidget);
    await t.tap(find.text('Build your first plan'));
    await settle(t);
    expect(find.byType(PlanBuilderScreen), findsOneWidget);
  });

  testWidgets('no overflow at 360dp and 1.5x text', (t) async {
    await seedActive();
    await t.binding.setSurfaceSize(const Size(360, 2400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        theme: lockoutTestTheme(),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 2400),
            textScaler: TextScaler.linear(1.5),
          ),
          child: Scaffold(body: RoutinesTab()),
        ),
      ),
    );
    await settle(t);
    expect(t.takeException(), isNull);
  });
}
