import 'package:flutter/material.dart';

import '../data/exercise_library.dart';
import '../models/models.dart';
import '../services/database_service.dart';
import '../services/display_units.dart';
import '../services/numeric_guard.dart';
import '../services/plan_draft.dart' show kWeekTags;
import '../services/plan_repository.dart';
import '../services/schedule_service.dart';
import '../theme/lockout_colors.dart';
import '../widgets/house/nv_exercise_picker.dart'
    show showExercisePicker, showExercisesPicker;
import '../widgets/pv/pv.dart';
import 'exercise_player_screen.dart';
import 'plan_builder_screen.dart';

/// A fresh row id. Time-based rather than a counter/uuid dependency; every
/// caller inserts immediately.
String _newId() => DateTime.now().microsecondsSinceEpoch.toString();

const _weekdayNames = {
  'SAT': 'Saturday',
  'SUN': 'Sunday',
  'MON': 'Monday',
  'TUE': 'Tuesday',
  'WED': 'Wednesday',
  'THU': 'Thursday',
  'FRI': 'Friday',
};

String _shortTag(String tag) =>
    tag.length == 3 ? '${tag[0]}${tag.substring(1).toLowerCase()}' : tag;

String _todayTag() =>
    const ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'][DateTime.now()
            .weekday -
        1];

/// Bottom sheet on the canvas surface with a title; scrolls above the keyboard.
Future<T?> _showSheet<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) {
  final c = LockoutColors.of(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: c.canvas,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: Theme.of(ctx).textTheme.titleLarge),
            ),
            const SizedBox(height: 16),
            builder(ctx),
          ],
        ),
      ),
    ),
  );
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  required String cancelLabel,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(cancelLabel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok == true;
}

class RoutinesTab extends StatefulWidget {
  final VoidCallback? onOpenSettings;
  final ValueChanged<ScheduledDay>? onStartDay;

  /// Starts today's scheduled session. Null when the tab is pumped
  /// standalone (widget tests).
  final VoidCallback? onStartToday;

  // Non-const constructor: see "Why some constructors in this app are
  // not const" at the top of lib/widgets/day_block.dart.
  // ignore: prefer_const_constructors_in_immutables
  RoutinesTab({
    super.key,
    this.onStartToday,
    this.onOpenSettings,
    this.onStartDay,
  });

  @override
  State<RoutinesTab> createState() => RoutinesTabState();
}

class RoutinesTabState extends State<RoutinesTab> {
  List<Routine> _routines = [];
  final Map<String, List<TrainingDay>> _routineDays = {};
  final Map<String, List<ExerciseDef>> _dayExercises = {};
  final Map<String, List<WarmupItem>> _dayWarmups = {};
  final Map<String, List<FinisherItem>> _dayFinishers = {};
  String _activeRoutineId = '';
  String? _selectedDayId;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadAllRoutinesData();
  }

  /// Called by MainScreen when this tab becomes visible again.
  Future<void> reload() => _loadAllRoutinesData();

  Future<void> _loadAllRoutinesData() async {
    final db = DatabaseService.instance;
    final routines = (await db.getRoutines()).map(Routine.fromMap).toList();

    final days = <String, List<TrainingDay>>{};
    final exercises = <String, List<ExerciseDef>>{};
    final warmups = <String, List<WarmupItem>>{};
    final finishers = <String, List<FinisherItem>>{};

    for (final r in routines) {
      final dayList = (await db.getDaysForRoutine(r.id))
          .map(TrainingDay.fromMap)
          .toList();
      days[r.id] = dayList;
      for (final d in dayList) {
        exercises[d.id] = (await db.getExercisesForDay(d.id))
            .map(ExerciseDef.fromMap)
            .toList();
        warmups[d.id] =
            (await db.getWarmupsForDay(d.id)).map(WarmupItem.fromMap).toList();
        finishers[d.id] = (await db.getFinishersForDay(d.id))
            .map(FinisherItem.fromMap)
            .toList();
      }
    }

    final active = await db.getActiveRoutine();

    if (!mounted) return;
    setState(() {
      _routines = routines;
      _routineDays
        ..clear()
        ..addAll(days);
      _dayExercises
        ..clear()
        ..addAll(exercises);
      _dayWarmups
        ..clear()
        ..addAll(warmups);
      _dayFinishers
        ..clear()
        ..addAll(finishers);
      _activeRoutineId = active == null ? '' : active['id'] as String;
      _isLoading = false;
    });
  }

  // --- NAVIGATION ---

  void _openVideo(String name, String url) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ExercisePlayerScreen(exerciseName: name, videoUrl: url),
      ),
    );
  }

  void _openPlayer(ExerciseDef ex) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ExercisePlayerScreen(
          exerciseName: ex.name,
          sets: ex.targetSets,
          repsMin: ex.targetRepsMin,
          repsMax: ex.targetRepsMax,
          restS: ex.restDefaultS,
          videoUrl: ex.videoUrl,
        ),
      ),
    );
  }

  Future<void> _openBuilder({String? routineId}) async {
    await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => PlanBuilderScreen(routineId: routineId),
      ),
    );
    if (mounted) await reload();
  }

  // --- MUTATIONS ---

  Future<void> _refreshAfter(Future<bool?> Function() action) async {
    final changed = await action();
    if (changed == true && mounted) await reload();
  }

  Future<bool?> _openSubItemSheet({
    required String dayId,
    required bool isWarmup,
    required int index,
  }) =>
      _showSheet<bool>(
        context,
        title: isWarmup ? 'Add warm-up' : 'Add finisher',
        builder: (_) =>
            _SubItemForm(dayId: dayId, isWarmup: isWarmup, index: index),
      );

  /// Resolves `true` only if exercises were added.
  Future<bool?> _addExerciseToDay(String dayId) async {
    final picked = await showExercisesPicker(context);
    if (picked == null || picked.isEmpty || !mounted) return null;
    final start = (_dayExercises[dayId] ?? []).length;
    final batch = _newId();
    try {
      await DatabaseService.instance.insertExercises([
        for (var i = 0; i < picked.length; i++)
          ExerciseDef(
            id: '$batch-$i',
            dayId: dayId,
            name: picked[i].name,
            targetSets: picked[i].sets,
            targetRepsMin: picked[i].repsMin,
            targetRepsMax: picked[i].repsMax,
            muscleGroup: picked[i].muscleGroup,
            orderIndex: start + i,
          ).toMap(),
      ]);
      return true;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Exercises not added. Please try again.'),
          ),
        );
      }
      return false;
    }
  }

  /// Resolves `true` if the exercise was saved or removed.
  Future<bool?> _openExerciseSheet(ExerciseDef ex) => _showSheet<bool>(
        context,
        title: 'Edit exercise',
        builder: (_) => _ExerciseForm(ex: ex, onWatch: _openVideo),
      );

  Future<void> _confirmDeleteRoutine(Routine routine) async {
    final confirmed = await _confirm(
      context,
      title: 'Delete routine?',
      body:
          '"${routine.name}" and its planned days and exercises will be removed. Completed workouts stay in your history.',
      confirmLabel: 'Delete',
      cancelLabel: 'Keep routine',
    );
    if (!confirmed || !mounted) return;
    await PlanRepository().delete(routine.id);
    if (mounted) await reload();
  }

  Future<void> _setActive(Routine routine) async {
    await DatabaseService.instance.setActiveRoutine(routine.id);
    if (mounted) await reload();
  }

  // --- BUILD ---

  TrainingDay? _selectedDay(List<TrainingDay> days) {
    if (days.isEmpty) return null;
    final picked = days.where((d) => d.id == _selectedDayId).firstOrNull;
    if (picked != null) return picked;
    final today = days
        .where((d) => d.tag.toUpperCase() == _todayTag() && !d.isRestDay)
        .firstOrNull;
    return today ??
        days.where((d) => !d.isRestDay).firstOrNull ??
        days.first;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final active = _routines.where((r) => r.id == _activeRoutineId).firstOrNull;
    final activeDays = active == null
        ? const <TrainingDay>[]
        : (_routineDays[active.id] ?? const <TrainingDay>[]);
    final selected = _selectedDay(activeDays);

    return Material(
      color: c.canvas,
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            24 + PvNavBar.reservedHeight,
          ),
          children: [
            // Artboard header: title and an ink "New plan" pill only.
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Training',
                      style: text.headlineLarge!.copyWith(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.9,
                        color: c.ink,
                      ),
                    ),
                  ),
                ),
                _NewPlanPill(onPressed: () => _openBuilder()),
              ],
            ),
            const SizedBox(height: 18),
            if (_routines.isEmpty)
              PvCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('No plan yet', style: text.titleLarge),
                    const SizedBox(height: 8),
                    Text(
                      'Pick a ready-made split or build your own week in one screen.',
                      style: text.bodyMedium!.copyWith(color: c.muted),
                    ),
                    const SizedBox(height: 20),
                    PvPillButton(
                      label: 'Build your first plan',
                      tone: PvPillTone.primary,
                      expand: true,
                      onPressed: () => _openBuilder(),
                    ),
                  ],
                ),
              ),
            if (active != null) ...[
              _hero(active, activeDays, selected),
              const SizedBox(height: 18),
              if (selected != null)
                ..._dayDetail(active, selected)
              else
                PvSectionHeader(
                  title: 'No training days yet',
                  actionLabel: 'Edit plan',
                  onAction: () => _openBuilder(routineId: active.id),
                ),
            ],
            if (_routines.isNotEmpty) ...[
              const SizedBox(height: 12),
              const PvSectionHeader(title: 'Your plans'),
              const SizedBox(height: 8),
              for (final r in _routines) ...[
                _planRow(r),
                const SizedBox(height: 10),
              ],
            ],
            const SizedBox(height: 12),
            const PvSectionHeader(title: 'Exercise library'),
            const SizedBox(height: 8),
            PvCard(
              onTap: () async {
                final picked = await showExercisePicker(context);
                if (picked != null && mounted) _openVideo(picked.name, '');
              },
              child: Row(
                children: [
                  const PvIconCircle(
                    icon: Icons.search_rounded,
                    semanticLabel: 'Search',
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Explore exercises', style: text.titleSmall),
                        Text(
                          'Search by name, muscle or equipment',
                          style: text.bodySmall!.copyWith(color: c.muted),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: c.muted),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hero(Routine active, List<TrainingDay> days, TrainingDay? selected) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final trainingDays = days.where((d) => !d.isRestDay).length;
    final exerciseCount = days.fold(
      0,
      (s, d) => s + (_dayExercises[d.id] ?? const []).length,
    );
    final weekday = active.schedulingMode == SchedulingMode.weekday;
    final today = _todayTag();

    // Artboard .day: 38x46, radius 16, 11px w700, label over a "●" marker
    // (training) or a dimmed "Rest". Today is white with primary text.
    Widget chip({
      required String label,
      String? sub,
      required bool training,
      required bool isToday,
      required bool isSelected,
      required String semantic,
      VoidCallback? onTap,
    }) {
      final fill = isToday
          ? c.card
          : c.onPrimary.withValues(alpha: training ? 0.28 : 0.14);
      final fg = isToday ? c.primary : c.onPrimary;
      final style = text.labelSmall!.copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        height: 1.2,
        color: fg,
      );
      final radius = BorderRadius.circular(isSelected && !isToday ? 12 : 16);
      return Semantics(
        button: onTap != null,
        selected: isSelected,
        label: semantic,
        excludeSemantics: true,
        child: SizedBox(
          width: 38,
          height: 46,
          child: Material(
            color: fill,
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: isSelected && !isToday
                  ? BorderSide(color: c.onPrimary, width: 1.5)
                  : BorderSide.none,
            ),
            child: InkWell(
              borderRadius: radius,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(label, style: style),
                      const SizedBox(height: 2),
                      if (sub != null)
                        Opacity(
                          opacity: 0.7,
                          child: Text(sub, style: style),
                        )
                      else
                        ExcludeSemantics(child: Text('●', style: style)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final chips = <Widget>[
      if (weekday)
        for (final tag in kWeekTags)
          () {
            final day = days
                .where((d) => d.tag.toUpperCase() == tag)
                .firstOrNull;
            final training = day != null && !day.isRestDay;
            return chip(
              label: _shortTag(tag),
              sub: training ? null : 'Rest',
              training: training,
              isToday: tag == today,
              isSelected: day != null && day.id == selected?.id,
              semantic:
                  '${_weekdayNames[tag]}, ${training ? day.name : 'rest'}',
              onTap: day == null
                  ? null
                  : () => setState(() => _selectedDayId = day.id),
            );
          }()
      else
        for (final day in days)
          chip(
            label: 'D${day.orderIndex + 1}',
            sub: day.isRestDay ? 'Rest' : null,
            training: !day.isRestDay,
            isToday: false,
            isSelected: day.id == selected?.id,
            semantic: 'Day ${day.orderIndex + 1}, ${day.name}',
            onTap: () => setState(() => _selectedDayId = day.id),
          ),
    ];

    final onP = c.onPrimary;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: c.primary.withValues(alpha: 0.35),
            blurRadius: 30,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: ColoredBox(
          color: c.primary,
          child: Stack(
            children: [
              // Artboard: 220px glow at right:-70px, top:-80px.
              const Positioned.fill(
                child: PvSunsetGlow(
                  size: Size(220, 220),
                  alignment: Alignment.topRight,
                  offset: Offset(70, -80),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Active plan',
                      style: text.labelSmall!.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: onP.withValues(alpha: 0.9),
                      ),
                    ),
                    const SizedBox(height: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 250),
                      child: Text(
                        active.name,
                        style: text.headlineMedium!.copyWith(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.44,
                          color: onP,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '$trainingDays training ${trainingDays == 1 ? 'day' : 'days'} · $exerciseCount ${exerciseCount == 1 ? 'exercise' : 'exercises'}',
                      style: text.bodySmall!.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: onP.withValues(alpha: 0.9),
                      ),
                    ),
                    const SizedBox(height: 20),
                    // A week always fits one row, spread edge to edge.
                    if (weekday)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: chips,
                      )
                    else
                      Wrap(spacing: 6, runSpacing: 6, children: chips),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _dayDetail(Routine routine, TrainingDay day) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final exercises = _dayExercises[day.id] ?? const <ExerciseDef>[];
    final warmups = _dayWarmups[day.id] ?? const <WarmupItem>[];
    final finishers = _dayFinishers[day.id] ?? const <FinisherItem>[];
    final label = routine.schedulingMode == SchedulingMode.weekday
        ? (_weekdayNames[day.tag.toUpperCase()] ?? day.tag)
        : 'Day ${day.orderIndex + 1}';

    Widget extras(String title, String addLabel, List<(String, String, Future<void> Function())> items,
            VoidCallback onAdd) =>
        PvCard(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: text.titleSmall),
              for (final item in items)
                Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.$1, style: text.bodyMedium),
                            if (item.$2.isNotEmpty)
                              Text(
                                item.$2,
                                style: text.bodySmall!.copyWith(
                                  color: c.muted,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove ${item.$1}',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: item.$3,
                    ),
                  ],
                ),
              TextButton(
                onPressed: onAdd,
                style: TextButton.styleFrom(
                  foregroundColor: c.primary,
                  minimumSize: const Size(48, 48),
                ),
                child: Text(addLabel),
              ),
            ],
          ),
        );

    return [
      // Artboard: 18px w700 title, 13px w700 primary "Edit plan" link.
      Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                '$label · ${day.name}',
                style: text.titleMedium!.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: c.ink,
                ),
              ),
            ),
          ),
          TextButton(
            onPressed: () => _openBuilder(routineId: routine.id),
            style: TextButton.styleFrom(
              foregroundColor: c.primary,
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              textStyle: text.labelMedium!.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: const Text('Edit plan'),
          ),
        ],
      ),
      const SizedBox(height: 6),
      if (day.isRestDay)
        PvCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Recovery is part of the plan', style: text.titleSmall),
              const SizedBox(height: 4),
              Text(
                'Take the day to recover. Your next session will be ready when you are.',
                style: text.bodySmall!.copyWith(color: c.muted),
              ),
            ],
          ),
        )
      else ...[
        if (exercises.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Add an exercise to build this session.',
              style: text.bodyMedium!.copyWith(color: c.muted),
            ),
          ),
        for (var i = 0; i < exercises.length; i++) ...[
          _exerciseRow(exercises[i], i),
          const SizedBox(height: 10),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () =>
                _refreshAfter(() => _addExerciseToDay(day.id)),
            style: TextButton.styleFrom(
              foregroundColor: c.primary,
              minimumSize: const Size(48, 48),
            ),
            child: const Text('+ Add exercises'),
          ),
        ),
        const SizedBox(height: 8),
        extras(
          'Warm-up',
          '+ Add warm-up',
          [
            for (final w in warmups)
              (
                w.name,
                w.amt,
                () async {
                  await DatabaseService.instance.deleteWarmup(w.id);
                  await reload();
                },
              ),
          ],
          () => _refreshAfter(
            () => _openSubItemSheet(
              dayId: day.id,
              isWarmup: true,
              index: warmups.length,
            ),
          ),
        ),
        const SizedBox(height: 10),
        extras(
          'Finisher',
          '+ Add finisher',
          [
            for (final f in finishers)
              (
                f.name,
                f.amt,
                () async {
                  await DatabaseService.instance.deleteFinisher(f.id);
                  await reload();
                },
              ),
          ],
          () => _refreshAfter(
            () => _openSubItemSheet(
              dayId: day.id,
              isWarmup: false,
              index: finishers.length,
            ),
          ),
        ),
        if (exercises.isNotEmpty && widget.onStartDay != null) ...[
          const SizedBox(height: 16),
          PvPillButton(
            label: 'Start this day',
            icon: Icons.play_arrow_rounded,
            leadingDisc: true,
            tone: PvPillTone.primary,
            expand: true,
            onPressed: () => widget.onStartDay!(
              ScheduledDay(routine: routine, day: day, exercises: exercises),
            ),
          ),
        ],
      ],
      const SizedBox(height: 12),
    ];
  }

  Widget _exerciseRow(ExerciseDef ex, int i) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final group = ex.muscleGroup.isNotEmpty
        ? ex.muscleGroup
        : ExerciseLibrary.groupFor(ex.name);
    final reps = ex.targetRepsMin == ex.targetRepsMax
        ? '${ex.targetRepsMin}'
        : '${ex.targetRepsMin}–${ex.targetRepsMax}';
    // Artboard row: card radius 24, padding 10, 72dp cover, rest in 18px
    // w800 primary with a small muted "rest", 34dp outlined arrow circle.
    return PvCard(
      radius: 24,
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'Play ${ex.name}',
            child: GestureDetector(
              onTap: () => _openPlayer(ex),
              child: PvExerciseCover(
                exerciseName: ex.name,
                size: 72,
                radius: 20,
                showPlay: true,
                toneIndex: i,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _refreshAfter(() => _openExerciseSheet(ex)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ex.name,
                    style: text.titleSmall!.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: c.ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${group.isEmpty ? '' : '$group · '}${ex.targetSets} × $reps',
                    style: text.bodySmall!.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: c.muted,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text.rich(
                    TextSpan(
                      text: '${ex.restDefaultS}s',
                      style: text.titleMedium!.copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: c.primary,
                      ),
                      children: [
                        TextSpan(
                          text: ' rest',
                          style: text.labelSmall!.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: c.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Semantics(
            button: true,
            label: 'Edit ${ex.name}',
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _refreshAfter(() => _openExerciseSheet(ex)),
              child: SizedBox(
                width: 48,
                height: 48,
                child: Center(
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: c.primary.withValues(alpha: 0.22),
                        width: 1.5,
                      ),
                    ),
                    child: Icon(Icons.north_east_rounded,
                        size: 14, color: c.ink),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _planRow(Routine r) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final n = (_routineDays[r.id] ?? const []).length;
    final isActive = r.id == _activeRoutineId;
    return PvCard(
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
      onTap: () => _openBuilder(routineId: r.id),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r.name, style: text.titleSmall),
                Text(
                  isActive ? 'Active plan' : '$n ${n == 1 ? 'day' : 'days'}',
                  style: text.bodySmall!.copyWith(
                    color: isActive ? c.primary : c.muted,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Plan options for ${r.name}',
            onSelected: (v) {
              switch (v) {
                case 'active':
                  _setActive(r);
                case 'edit':
                  _openBuilder(routineId: r.id);
                case 'delete':
                  _confirmDeleteRoutine(r);
              }
            },
            itemBuilder: (_) => [
              if (!isActive)
                const PopupMenuItem(value: 'active', child: Text('Set active')),
              const PopupMenuItem(value: 'edit', child: Text('Edit')),
              const PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
    );
  }
}

/// Artboard "New plan": 44dp ink stadium, 18dp plus, 14px w700 label.
class _NewPlanPill extends StatelessWidget {
  const _NewPlanPill({required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      button: true,
      label: 'New plan',
      excludeSemantics: true,
      child: SizedBox(
        height: 48,
        child: Center(
          child: Material(
            color: c.ink,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: Container(
                height: 44,
                padding: const EdgeInsets.fromLTRB(12, 0, 16, 0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_rounded, size: 18, color: c.card),
                    const SizedBox(width: 6),
                    Text(
                      'New plan',
                      style: text.labelLarge!.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: c.card,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// --- FORM WIDGETS ---
//
// Each sheet form owns its controllers in `State`, so they are disposed when
// the sheet is actually removed from the tree (after its exit animation), not
// when the sheet's Future completes while it is still mounted.

class _SubItemForm extends StatefulWidget {
  final String dayId;
  final bool isWarmup;
  final int index;

  const _SubItemForm({
    required this.dayId,
    required this.isWarmup,
    required this.index,
  });

  @override
  State<_SubItemForm> createState() => _SubItemFormState();
}

class _SubItemFormState extends State<_SubItemForm> {
  final _nameCtrl = TextEditingController();
  final _amtCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _amtCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) return;
    final db = DatabaseService.instance;
    if (widget.isWarmup) {
      await db.insertWarmup(
        WarmupItem(
          id: _newId(),
          dayId: widget.dayId,
          name: _nameCtrl.text.trim(),
          amt: _amtCtrl.text.trim(),
          orderIndex: widget.index,
        ).toMap(),
      );
    } else {
      await db.insertFinisher(
        FinisherItem(
          id: _newId(),
          dayId: widget.dayId,
          name: _nameCtrl.text.trim(),
          amt: _amtCtrl.text.trim(),
          orderIndex: widget.index,
        ).toMap(),
      );
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PvField(label: 'Movement', controller: _nameCtrl),
        const SizedBox(height: 16),
        PvField(label: 'Amount', controller: _amtCtrl),
        const SizedBox(height: 20),
        PvPillButton(label: 'Add', expand: true, onPressed: _save),
      ],
    );
  }
}

class _ExerciseForm extends StatefulWidget {
  final ExerciseDef ex;
  final void Function(String name, String videoUrl) onWatch;

  const _ExerciseForm({required this.ex, required this.onWatch});

  @override
  State<_ExerciseForm> createState() => _ExerciseFormState();
}

class _ExerciseFormState extends State<_ExerciseForm> {
  late final TextEditingController _setsCtrl;
  late final TextEditingController _repsMinCtrl;
  late final TextEditingController _repsMaxCtrl;
  late final TextEditingController _weightCtrl;
  late final TextEditingController _restCtrl;
  late final TextEditingController _noteCtrl;
  late final TextEditingController _videoCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    final ex = widget.ex;
    _setsCtrl = TextEditingController(text: ex.targetSets.toString());
    _repsMinCtrl = TextEditingController(text: ex.targetRepsMin.toString());
    _repsMaxCtrl = TextEditingController(text: ex.targetRepsMax.toString());
    _weightCtrl = TextEditingController(
      text: ex.targetWeightKg == 0
          ? ''
          : DisplayUnits.value(ex.targetWeightKg).toString(),
    );
    _restCtrl = TextEditingController(text: ex.restDefaultS.toString());
    _noteCtrl = TextEditingController(text: ex.note);
    _videoCtrl = TextEditingController(text: ex.videoUrl);
  }

  @override
  void dispose() {
    _setsCtrl.dispose();
    _repsMinCtrl.dispose();
    _repsMaxCtrl.dispose();
    _weightCtrl.dispose();
    _restCtrl.dispose();
    _noteCtrl.dispose();
    _videoCtrl.dispose();
    super.dispose();
  }

  String get _group => widget.ex.muscleGroup.isNotEmpty
      ? widget.ex.muscleGroup
      : ExerciseLibrary.groupFor(widget.ex.name);

  Future<void> _save() async {
    final ex = widget.ex;
    final targetSets = int.tryParse(_setsCtrl.text);
    final minReps = int.tryParse(_repsMinCtrl.text);
    final maxReps = int.tryParse(_repsMaxCtrl.text);
    final rest = int.tryParse(_restCtrl.text);
    if (targetSets == null ||
        targetSets < 1 ||
        minReps == null ||
        minReps < 1 ||
        maxReps == null ||
        maxReps < minReps ||
        rest == null ||
        rest < 0) {
      // Shown inside the sheet: a snackbar would sit behind it.
      setState(() => _error =
          'Use positive sets and reps, a valid rep range, and a non-negative rest time.');
      return;
    }
    await DatabaseService.instance.updateExercise(
      ex
          .copyWith(
            targetSets: targetSets,
            targetRepsMin: minReps,
            targetRepsMax: maxReps,
            // A non-finite weight would poison session volume; same guard
            // Settings and Body use.
            targetWeightKg: DisplayUnits.toKg(
              NumericGuard.sanitiseKg(_weightCtrl.text),
            ),
            restDefaultS: rest,
            note: _noteCtrl.text.trim(),
            videoUrl: _videoCtrl.text.trim(),
            muscleGroup: _group,
          )
          .toMap(),
    );
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _remove() async {
    await DatabaseService.instance.deleteExercise(widget.ex.id);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final ex = widget.ex;
    final group = _group;

    Widget num(String label, TextEditingController ctrl) => PvField(
          label: label,
          controller: ctrl,
          keyboardType: TextInputType.number,
        );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            PvExerciseCover(exerciseName: ex.name, size: 56, radius: 16),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(ex.name, style: text.titleMedium),
                  if (group.isNotEmpty)
                    Text(group, style: text.bodySmall!.copyWith(color: c.muted)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        PvPillButton(
          label: 'Watch form',
          icon: Icons.play_arrow_rounded,
          tone: PvPillTone.soft,
          height: 48,
          onPressed: () => widget.onWatch(ex.name, _videoCtrl.text.trim()),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(child: num('Sets', _setsCtrl)),
            const SizedBox(width: 10),
            Expanded(child: num('Min reps', _repsMinCtrl)),
            const SizedBox(width: 10),
            Expanded(child: num('Max reps', _repsMaxCtrl)),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: num('Weight (${DisplayUnits.unit})', _weightCtrl)),
            const SizedBox(width: 10),
            Expanded(child: num('Rest (sec)', _restCtrl)),
          ],
        ),
        const SizedBox(height: 16),
        PvField(label: 'Note', controller: _noteCtrl),
        const SizedBox(height: 4),
        Text(
          'Cues, injury notes, tempo...',
          style: text.bodySmall!.copyWith(color: c.muted),
        ),
        const SizedBox(height: 16),
        PvField(label: 'Pinned video URL (optional)', controller: _videoCtrl),
        const SizedBox(height: 4),
        Text(
          'Leave empty to search YouTube for a form demo. Paste a link to pin one.',
          style: text.bodySmall!.copyWith(color: c.muted),
        ),
        if (_error != null) ...[
          const SizedBox(height: 16),
          Semantics(
            liveRegion: true,
            child: Text(
              _error!,
              style: text.bodyMedium!.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        PvPillButton(label: 'Save changes', expand: true, onPressed: _save),
        const SizedBox(height: 10),
        PvPillButton(
          label: 'Remove exercise',
          tone: PvPillTone.outline,
          expand: true,
          onPressed: _remove,
        ),
      ],
    );
  }
}
