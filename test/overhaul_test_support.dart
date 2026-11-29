import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:lockout/services/database_service.dart';
import 'package:lockout/services/schedule_service.dart';
import 'package:lockout/widgets/house/nv_expressive.dart';
import 'test_helpers.dart';

void useTestDatabase() {
  setUpAll(() {
    databaseFactory = databaseFactoryFfiNoIsolate;
    DatabaseService.testDatabasePath = inMemoryDatabasePath;
  });
  setUp(() => wipeDatabaseAndReseed(DatabaseService.instance));
}

Future<void> pumpPage(WidgetTester t, Widget page) async {
  await t.binding.setSurfaceSize(const Size(600, 2400));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(MaterialApp(theme: lockoutTestTheme(), home: page));
  await settle(t);
}

Finder field(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is NvField && w.label == label),
  matching: find.byType(TextFormField),
);
Future<void> press(WidgetTester t, String label) async {
  final f = find.text(label).last;
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await settle(t);
}

Future<void> flushUndo(WidgetTester t) => t.pump(const Duration(seconds: 6));

/// Removes every plan (routines, days, exercises, warm-ups, finishers) and
/// clears the active plan. Workout history is left alone.
Future<void> clearAllRoutines() async {
  final db = DatabaseService.instance;
  final d = await db.database;
  for (final t in ['exercises', 'warmups', 'finishers', 'training_days', 'routines']) {
    await d.delete(t);
  }
  await db.saveSetting('active_routine_id', '');
}

/// Seeds plan 'seed' ("Seed plan", weekday mode) with one Sunday day
/// 'seed-d0' ("Chest & Back") holding Barbell Bench Press 4x6-10 ('seed-e0')
/// and T-Bar Row 3x8-12 ('seed-e1'). Returns the routine id.
Future<String> seedPlanWithTwoExercises() async {
  final d = await DatabaseService.instance.database;
  await d.insert('routines', {
    'id': 'seed',
    'name': 'Seed plan',
    'scheduling_mode': 'WEEKDAY',
    'is_active': 1,
    'created_at': DateTime(2026, 11, 1).toIso8601String(),
  }, conflictAlgorithm: ConflictAlgorithm.replace);
  await d.insert('training_days', {
    'id': 'seed-d0',
    'routine_id': 'seed',
    'name': 'Chest & Back',
    'tag': 'SUN',
    'order_index': 0,
    'focus': '',
    'note': '',
    'is_rest_day': 0,
  }, conflictAlgorithm: ConflictAlgorithm.replace);
  Map<String, Object?> ex(String id, String name, int sets, int min, int max,
          String group, int order) =>
      {
        'id': id,
        'day_id': 'seed-d0',
        'name': name,
        'target_sets': sets,
        'target_reps_min': min,
        'target_reps_max': max,
        'target_weight_kg': 0.0,
        'rest_default_s': 60,
        'note': '',
        'video_url': '',
        'muscle_group': group,
        'order_index': order,
      };
  await d.insert('exercises', ex('seed-e0', 'Barbell Bench Press', 4, 6, 10, 'Chest', 0),
      conflictAlgorithm: ConflictAlgorithm.replace);
  await d.insert('exercises', ex('seed-e1', 'T-Bar Row', 3, 8, 12, 'Back', 1),
      conflictAlgorithm: ConflictAlgorithm.replace);
  return 'seed';
}

/// Seeds one completed session (with two set rows) for [routineId] on its
/// first day, if it has one.
Future<void> seedCompletedSession({required String routineId}) async {
  final db = DatabaseService.instance;
  final d = await db.database;
  final days = await db.getDaysForRoutine(routineId);
  final dayId = days.isEmpty ? '' : days.first['id'] as String;
  final dayName = days.isEmpty ? 'Workout' : days.first['name'] as String;
  final sessionId = 'session-$routineId';
  await d.insert('session_logs', {
    'id': sessionId,
    'day_name': dayName,
    'date_str': '2026-11-28',
    'duration_seconds': 3000,
    'total_volume_kg': 1200.0,
    'status': 'completed',
    'routine_id': routineId,
    'day_id': dayId,
    'total_sets': 2,
    'kcal_burned': 250.0,
  }, conflictAlgorithm: ConflictAlgorithm.replace);
  for (var i = 0; i < 2; i++) {
    await d.insert('set_logs', {
      'id': '$sessionId-s$i',
      'session_exercise_id': '$sessionId-x0',
      'session_id': sessionId,
      'exercise_name': 'Barbell Bench Press',
      'set_index': i,
      'weight_kg': 60.0,
      'reps': 8,
      'is_completed': 1,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}

/// Writes the 'profile_name' setting Today greets with.
Future<void> seedProfileName(String name) =>
    DatabaseService.instance.saveSetting('profile_name', name);

/// Seeds an active weekday plan 'today-plan' whose day for today's weekday
/// is [name] with [exercises] exercises sharing [sets] sets. Returns its id.
Future<String> seedWeekdayPlanWithToday(
  String name, {
  int exercises = 1,
  int sets = 1,
}) async {
  await clearAllRoutines();
  final d = await DatabaseService.instance.database;
  await d.insert('routines', {
    'id': 'today-plan',
    'name': 'Today plan',
    'scheduling_mode': 'WEEKDAY',
    'is_active': 1,
    'created_at': DateTime(2026, 11, 1).toIso8601String(),
  }, conflictAlgorithm: ConflictAlgorithm.replace);
  await d.insert('training_days', {
    'id': 'today-d0',
    'routine_id': 'today-plan',
    'name': name,
    'tag': ScheduleService.weekdayCode(DateTime.now()),
    'order_index': 0,
    'focus': '',
    'note': '',
    'is_rest_day': 0,
  }, conflictAlgorithm: ConflictAlgorithm.replace);
  for (var i = 0; i < exercises; i++) {
    final share = sets ~/ exercises + (i < sets % exercises ? 1 : 0);
    await d.insert('exercises', {
      'id': 'today-e$i',
      'day_id': 'today-d0',
      'name': 'Exercise ${i + 1}',
      'target_sets': share < 1 ? 1 : share,
      'target_reps_min': 8,
      'target_reps_max': 12,
      'target_weight_kg': 0.0,
      'rest_default_s': 60,
      'note': '',
      'video_url': '',
      'muscle_group': 'Chest',
      'order_index': i,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
  await DatabaseService.instance.saveSetting('active_routine_id', 'today-plan');
  return 'today-plan';
}

/// Seeds an active weekday plan with a training day tomorrow and nothing
/// planned today.
Future<void> seedWeekdayPlanWithRestToday() async {
  await clearAllRoutines();
  final d = await DatabaseService.instance.database;
  await d.insert('routines', {
    'id': 'rest-plan',
    'name': 'Rest plan',
    'scheduling_mode': 'WEEKDAY',
    'is_active': 1,
    'created_at': DateTime(2026, 11, 1).toIso8601String(),
  }, conflictAlgorithm: ConflictAlgorithm.replace);
  await d.insert('training_days', {
    'id': 'rest-d0',
    'routine_id': 'rest-plan',
    'name': 'Legs',
    'tag': ScheduleService.weekdayCode(
      DateTime.now().add(const Duration(days: 1)),
    ),
    'order_index': 0,
    'focus': '',
    'note': '',
    'is_rest_day': 0,
  }, conflictAlgorithm: ConflictAlgorithm.replace);
  await DatabaseService.instance.saveSetting('active_routine_id', 'rest-plan');
}

/// Pumps [page] at 360x800 with 1.5x text, the size where labels clip.
Future<void> pumpAtNarrowLargeText(WidgetTester t, Widget page) async {
  await t.binding.setSurfaceSize(const Size(360, 800));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(
    MaterialApp(
      theme: lockoutTestTheme(),
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.5),
          ),
          child: Scaffold(body: page),
        ),
      ),
    ),
  );
  await settle(t);
}
