import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../models/models.dart';
import 'database_service.dart';
import 'plan_draft.dart';

/// Reads and writes whole plans as [PlanDraft]s, each write in one transaction.
///
/// Foreign-key cascades are not enabled on this database, so every child row
/// (exercises, warm-ups, finishers) is deleted explicitly.
class PlanRepository {
  PlanRepository({DatabaseService? db}) : _db = db ?? DatabaseService.instance;

  final DatabaseService _db;

  /// Throws inside the save transaction once days are written, to prove that
  /// a failed save rolls back completely.
  @visibleForTesting
  bool debugFailAfterDays = false;

  static const _weekdayNames = {
    'SAT': 'Saturday',
    'SUN': 'Sunday',
    'MON': 'Monday',
    'TUE': 'Tuesday',
    'WED': 'Wednesday',
    'THU': 'Thursday',
    'FRI': 'Friday',
  };

  static String _defaultDayName(SchedulingMode m, String tag, int i) =>
      m == SchedulingMode.weekday
          ? (_weekdayNames[tag] ?? 'Day ${i + 1}')
          : 'Day ${i + 1}';

  Future<PlanDraft> load(String routineId) async {
    final d = await _db.database;
    final rows = await d.query('routines', where: 'id = ?', whereArgs: [routineId]);
    if (rows.isEmpty) throw StateError('No plan with id $routineId');
    final routine = Routine.fromMap(rows.first);
    final days = <DraftDay>[];
    for (final day in await _db.getDaysForRoutine(routineId)) {
      final dayId = day['id'] as String;
      final exercises = [
        for (final e in await _db.getExercisesForDay(dayId))
          DraftExercise(
            id: e['id'] as String,
            name: e['name'] as String,
            sets: e['target_sets'] as int,
            repsMin: e['target_reps_min'] as int,
            repsMax: e['target_reps_max'] as int,
            muscleGroup: (e['muscle_group'] as String?) ?? '',
            restS: (e['rest_default_s'] as int?) ?? 60,
            note: (e['note'] as String?) ?? '',
            weightKg: ((e['target_weight_kg'] as num?) ?? 0).toDouble(),
            videoUrl: (e['video_url'] as String?) ?? '',
          ),
      ];
      days.add(DraftDay(
        id: dayId,
        tag: day['tag'] as String,
        name: day['name'] as String,
        focus: (day['focus'] as String?) ?? '',
        exercises: exercises,
      ));
    }
    // Rotating plans from v1.5 can carry weekday or repeated tags; number
    // them D1..Dn in order so cycle editing works. Day ids are kept, so a
    // save keeps workout history linked.
    final mode = routine.schedulingMode;
    return PlanDraft(
      routineId: routine.id,
      name: routine.name,
      mode: mode,
      days: mode == SchedulingMode.rotating
          ? [for (var i = 0; i < days.length; i++) days[i].copyWith(tag: 'D${i + 1}')]
          : days,
    );
  }

  /// Writes the whole draft in ONE transaction and returns the routine id.
  /// New routine: inserts routine, days, exercises; becomes active if it is
  /// the first routine. Existing routine: updates name/mode, upserts kept days
  /// and exercises by id (preserving ids so history keeps matching), deletes
  /// removed days AND their warm-ups, finishers and exercises explicitly
  /// (foreign-key cascades are not enabled), and leaves warm-ups/finishers of
  /// kept days untouched.
  Future<String> save(PlanDraft draft) async {
    if (!draft.isValid) {
      throw ArgumentError('Plan needs a name and at least one day');
    }
    final d = await _db.database;
    final now = DateTime.now();
    final routineId = draft.routineId ?? now.microsecondsSinceEpoch.toString();
    final hadRoutines = (await _db.getRoutines()).isNotEmpty;
    var seq = 0;
    String newId(String prefix) =>
        '$routineId-$prefix${now.microsecondsSinceEpoch}-${seq++}';

    await d.transaction((txn) async {
      final existing =
          await txn.query('routines', where: 'id = ?', whereArgs: [routineId]);
      final routineRow = Routine(
        id: routineId,
        name: draft.name.trim(),
        schedulingMode: draft.mode,
        createdAt: existing.isEmpty
            ? now.toIso8601String()
            : existing.first['created_at'] as String,
      ).toMap();
      if (existing.isEmpty) {
        await txn.insert('routines', routineRow);
      } else {
        await txn.update(
          'routines',
          {
            'name': routineRow['name'],
            'scheduling_mode': routineRow['scheduling_mode'],
          },
          where: 'id = ?',
          whereArgs: [routineId],
        );
      }

      final oldDays = await txn
          .query('training_days', where: 'routine_id = ?', whereArgs: [routineId]);
      final keptDayIds = draft.days.map((x) => x.id).whereType<String>().toSet();
      for (final od in oldDays) {
        final id = od['id'] as String;
        if (keptDayIds.contains(id)) continue;
        await _deleteDay(txn, id);
      }

      for (var i = 0; i < draft.days.length; i++) {
        final day = draft.days[i];
        final dayId = day.id ?? newId('d');
        final name = day.name.trim().isNotEmpty
            ? day.name.trim()
            : _defaultDayName(draft.mode, day.tag, i);
        final row = {
          'id': dayId,
          'routine_id': routineId,
          'name': name,
          'tag': day.tag,
          'order_index': i,
          'focus': day.focus,
        };
        if (day.id == null) {
          await txn.insert('training_days', {...row, 'note': '', 'is_rest_day': 0});
        } else {
          await txn.update('training_days', row, where: 'id = ?', whereArgs: [dayId]);
        }
        if (debugFailAfterDays) throw StateError('test failure');

        final oldEx =
            await txn.query('exercises', where: 'day_id = ?', whereArgs: [dayId]);
        final keptEx = day.exercises.map((e) => e.id).whereType<String>().toSet();
        for (final oe in oldEx) {
          if (!keptEx.contains(oe['id'])) {
            await txn.delete('exercises', where: 'id = ?', whereArgs: [oe['id']]);
          }
        }
        for (var j = 0; j < day.exercises.length; j++) {
          final e = day.exercises[j];
          final exRow = {
            'day_id': dayId,
            'name': e.name,
            'target_sets': e.sets,
            'target_reps_min': e.repsMin,
            'target_reps_max': e.repsMax,
            'target_weight_kg': e.weightKg,
            'rest_default_s': e.restS,
            'note': e.note,
            'video_url': e.videoUrl,
            'muscle_group': e.muscleGroup,
            'order_index': j,
          };
          if (e.id == null) {
            await txn.insert('exercises', {'id': newId('e'), ...exRow});
          } else {
            await txn.update('exercises', exRow, where: 'id = ?', whereArgs: [e.id]);
          }
        }
      }
    });
    if (!hadRoutines) await _db.setActiveRoutine(routineId);
    return routineId;
  }

  /// Deletes a plan and every day, exercise, warm-up and finisher under it in
  /// one transaction, and clears the active plan if it pointed here. Workout
  /// history (`session_logs`, `set_logs`) is never touched.
  Future<void> delete(String routineId) async {
    final d = await _db.database;
    await d.transaction((txn) async {
      final days = await txn
          .query('training_days', where: 'routine_id = ?', whereArgs: [routineId]);
      for (final day in days) {
        await _deleteDay(txn, day['id'] as String);
      }
      await txn.delete('routines', where: 'id = ?', whereArgs: [routineId]);
      await txn.update(
        'user_settings',
        {'value': ''},
        where: 'key = ? AND value = ?',
        whereArgs: ['active_routine_id', routineId],
      );
    });
  }

  static Future<void> _deleteDay(Transaction txn, String dayId) async {
    for (final t in ['exercises', 'warmups', 'finishers']) {
      await txn.delete(t, where: 'day_id = ?', whereArgs: [dayId]);
    }
    await txn.delete('training_days', where: 'id = ?', whereArgs: [dayId]);
  }
}
