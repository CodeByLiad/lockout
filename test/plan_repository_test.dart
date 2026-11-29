import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/models/models.dart';
import 'package:lockout/services/database_service.dart';
import 'package:lockout/services/plan_draft.dart';
import 'package:lockout/services/plan_repository.dart';
import 'package:lockout/widgets/house/nv_exercise_picker.dart';
import 'overhaul_test_support.dart';

const _bench = PickedExercise(name: 'Barbell Bench Press', muscleGroup: 'Chest',
    sets: 4, repsMin: 6, repsMax: 10);
const _row = PickedExercise(name: 'T-Bar Row', muscleGroup: 'Back',
    sets: 3, repsMin: 8, repsMax: 12);

void main() {
  useTestDatabase();
  final db = DatabaseService.instance;

  Future<void> clearRoutines() => clearAllRoutines();

  test('saving a new draft writes everything and activates the first plan', () async {
    await clearRoutines();
    final draft = const PlanDraft(name: 'Five day')
        .toggleWeekday('SUN').renameDay(0, 'Chest & Back').addExercises(0, [_bench, _row]);
    final id = await PlanRepository().save(draft);
    final days = await db.getDaysForRoutine(id);
    expect(days.single['name'], 'Chest & Back');
    final ex = await db.getExercisesForDay(days.single['id'] as String);
    expect(ex.map((e) => e['name']), ['Barbell Bench Press', 'T-Bar Row']);
    expect(ex.map((e) => e['order_index']), [0, 1]);
    expect((await db.getActiveRoutine())!['id'], id);
  });

  test('an unnamed day is saved with its weekday name', () async {
    await clearRoutines();
    final id = await PlanRepository()
        .save(const PlanDraft(name: 'P').toggleWeekday('SUN'));
    expect((await db.getDaysForRoutine(id)).single['name'], 'Sunday');
  });

  test('load then save round-trips and preserves ids', () async {
    await clearRoutines();
    final id = await PlanRepository().save(const PlanDraft(name: 'P')
        .toggleWeekday('SUN').addExercises(0, [_bench, _row]));
    final loaded = await PlanRepository().load(id);
    final dayId = loaded.days.single.id;
    final benchId = loaded.days.single.exercises.first.id;
    await PlanRepository().save(loaded.setSets(0, 0, 5).rename('P2'));
    final again = await PlanRepository().load(id);
    expect(again.name, 'P2');
    expect(again.days.single.id, dayId);
    expect(again.days.single.exercises.first.id, benchId);
    expect(again.days.single.exercises.first.sets, 5);
  });

  test('loading the seeded plan reads days and exercises in order', () async {
    final id = await seedPlanWithTwoExercises();
    final loaded = await PlanRepository().load(id);
    expect(loaded.name, 'Seed plan');
    expect(loaded.days.single.id, 'seed-d0');
    expect(loaded.days.single.name, 'Chest & Back');
    expect(loaded.days.single.exercises.map((e) => e.id), ['seed-e0', 'seed-e1']);
    expect(loaded.totalSets, 7);
  });

  test('removing a day deletes its children explicitly', () async {
    await clearRoutines();
    final id = await PlanRepository().save(const PlanDraft(name: 'P')
        .toggleWeekday('SUN').toggleWeekday('MON').addExercises(1, [_row]));
    final loaded = await PlanRepository().load(id);
    final monId = loaded.days[1].id!;
    await db.insertWarmup({'id': 'w1', 'day_id': monId, 'name': 'Walk', 'amt': '4 min', 'order_index': 0});
    await PlanRepository().save(loaded.toggleWeekday('MON'));
    expect(await db.getExercisesForDay(monId), isEmpty);
    expect(await db.getWarmupsForDay(monId), isEmpty);
    expect((await db.getDaysForRoutine(id)).length, 1);
  });

  test('a failure mid-save leaves the database unchanged', () async {
    await clearRoutines();
    final repo = PlanRepository(db: db)..debugFailAfterDays = true; // test hook
    await expectLater(repo.save(const PlanDraft(name: 'P')
        .toggleWeekday('SUN').addExercises(0, [_bench])), throwsStateError);
    expect(await db.getRoutines(), isEmpty);
  });

  test('saving a second plan does not steal active status', () async {
    await clearRoutines();
    final first = await PlanRepository().save(const PlanDraft(name: 'A').toggleWeekday('SUN'));
    await PlanRepository().save(const PlanDraft(name: 'B').toggleWeekday('MON'));
    expect((await db.getActiveRoutine())!['id'], first);
  });

  test('deleting a plan leaves no orphans and keeps workout history', () async {
    final id = await seedPlanWithTwoExercises();
    final other = await PlanRepository()
        .save(const PlanDraft(name: 'Other').toggleWeekday('MON').addExercises(0, [_row]));
    await db.insertWarmup({'id': 'w1', 'day_id': 'seed-d0', 'name': 'Walk', 'amt': '4 min', 'order_index': 0});
    await db.insertFinisher({'id': 'f1', 'day_id': 'seed-d0', 'name': 'Plank', 'amt': '60 s', 'order_index': 0});
    await seedCompletedSession(routineId: id);
    await db.setActiveRoutine(id);

    await PlanRepository().delete(id);

    final d = await db.database;
    expect(await d.query('routines', where: 'id = ?', whereArgs: [id]), isEmpty);
    expect(await d.query('training_days', where: 'routine_id = ?', whereArgs: [id]), isEmpty);
    for (final t in ['exercises', 'warmups', 'finishers']) {
      expect(await d.query(t, where: 'day_id = ?', whereArgs: ['seed-d0']), isEmpty, reason: t);
    }
    expect(await db.getSetting('active_routine_id'), '');
    // The other plan is untouched.
    final otherDraft = await PlanRepository().load(other);
    expect(otherDraft.days.single.exercises.single.name, 'T-Bar Row');
    // History survives.
    final sessions = await d.query('session_logs', where: 'routine_id = ?', whereArgs: [id]);
    expect(sessions, hasLength(1));
    final sets = await d.query('set_logs',
        where: 'session_id = ?', whereArgs: [sessions.single['id']]);
    expect(sets, isNotEmpty);
  });

  test('deleting a non-active plan keeps the active plan setting', () async {
    final id = await seedPlanWithTwoExercises();
    final other = await PlanRepository()
        .save(const PlanDraft(name: 'Other').toggleWeekday('MON'));
    await db.setActiveRoutine(other);
    await PlanRepository().delete(id);
    expect(await db.getSetting('active_routine_id'), other);
  });

  test('a rotating plan with repeated tags loads as D1..Dn and keeps ids', () async {
    await clearRoutines();
    final d = await db.database;
    await d.insert('routines', {
      'id': 'rot', 'name': 'Old cycle', 'scheduling_mode': 'ROTATING',
      'is_active': 1, 'created_at': DateTime(2026, 10, 1).toIso8601String(),
    });
    for (final (i, name) in [(0, 'Push'), (1, 'Pull')]) {
      await d.insert('training_days', {
        'id': 'rot-d$i', 'routine_id': 'rot', 'name': name, 'tag': 'SAT',
        'order_index': i, 'focus': '', 'note': '', 'is_rest_day': 0,
      });
    }
    await d.insert('exercises', {
      'id': 'rot-e0', 'day_id': 'rot-d1', 'name': 'T-Bar Row',
      'target_sets': 3, 'target_reps_min': 8, 'target_reps_max': 12,
      'target_weight_kg': 0.0, 'rest_default_s': 60, 'note': '',
      'video_url': '', 'muscle_group': 'Back', 'order_index': 0,
    });
    final loaded = await PlanRepository().load('rot');
    expect(loaded.mode, SchedulingMode.rotating);
    expect(loaded.days.map((x) => x.tag), ['D1', 'D2']);
    await PlanRepository().save(loaded);
    final days = await db.getDaysForRoutine('rot');
    expect(days.map((x) => x['id']), ['rot-d0', 'rot-d1']);
    expect(days.map((x) => x['name']), ['Push', 'Pull']);
    expect(days.map((x) => x['tag']), ['D1', 'D2']);
    expect((await db.getExercisesForDay('rot-d1')).single['id'], 'rot-e0');
  });
}
