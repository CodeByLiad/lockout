import 'package:flutter/foundation.dart';

import '../data/exercise_library.dart';
import '../data/routine_templates.dart';
import '../models/models.dart';
import '../widgets/house/nv_exercise_picker.dart' show PickedExercise;

/// Weekday tags in the user's week order (the week starts on Saturday).
const List<String> kWeekTags = ['SAT', 'SUN', 'MON', 'TUE', 'WED', 'THU', 'FRI'];

int _weekOrder(DraftDay a, DraftDay b) =>
    kWeekTags.indexOf(a.tag).compareTo(kWeekTags.indexOf(b.tag));

/// One exercise inside a [DraftDay]. A null [id] means it is not saved yet.
@immutable
class DraftExercise {
  const DraftExercise({
    this.id,
    required this.name,
    required this.sets,
    required this.repsMin,
    required this.repsMax,
    this.muscleGroup = '',
    this.restS = 60,
    this.note = '',
    this.weightKg = 0,
    this.videoUrl = '',
  });

  final String? id;
  final String name, muscleGroup, note, videoUrl;
  final int sets, repsMin, repsMax, restS;
  final double weightKg;

  DraftExercise copyWith({int? sets, int? repsMin, int? repsMax}) => DraftExercise(
        id: id,
        name: name,
        sets: sets ?? this.sets,
        repsMin: repsMin ?? this.repsMin,
        repsMax: repsMax ?? this.repsMax,
        muscleGroup: muscleGroup,
        restS: restS,
        note: note,
        weightKg: weightKg,
        videoUrl: videoUrl,
      );

  @override
  bool operator ==(Object other) =>
      other is DraftExercise &&
      other.id == id &&
      other.name == name &&
      other.sets == sets &&
      other.repsMin == repsMin &&
      other.repsMax == repsMax &&
      other.muscleGroup == muscleGroup &&
      other.restS == restS &&
      other.note == note &&
      other.weightKg == weightKg &&
      other.videoUrl == videoUrl;

  @override
  int get hashCode => Object.hash(
      id, name, sets, repsMin, repsMax, muscleGroup, restS, note, weightKg, videoUrl);
}

int _localKeySeq = 0;
String _nextLocalKey() => 'local-${_localKeySeq++}';

/// One training day inside a [PlanDraft]. A null [id] means it is not saved yet.
@immutable
class DraftDay {
  const DraftDay({
    this.id,
    this.localKey,
    required this.tag,
    required this.name,
    this.focus = '',
    this.exercises = const [],
  });

  /// A new, unsaved day with its own [localKey].
  DraftDay.fresh({
    required String tag,
    String name = '',
    String focus = '',
    List<DraftExercise> exercises = const [],
  }) : this(
          localKey: _nextLocalKey(),
          tag: tag,
          name: name,
          focus: focus,
          exercises: exercises,
        );

  final String? id;

  /// Identifies an unsaved day in the editor. Deliberately left out of
  /// equality: two drafts with the same content compare equal.
  final String? localKey;
  final String tag, name, focus;
  final List<DraftExercise> exercises;

  /// Stable identity for per-day UI state. Old plans may hold several days
  /// with the same [tag], so the tag cannot be used.
  String get key => id ?? localKey ?? 'tag:$tag';

  DraftDay copyWith({String? tag, String? name, List<DraftExercise>? exercises}) =>
      DraftDay(
        id: id,
        localKey: localKey,
        tag: tag ?? this.tag,
        name: name ?? this.name,
        focus: focus,
        exercises: exercises ?? this.exercises,
      );

  @override
  bool operator ==(Object other) =>
      other is DraftDay &&
      other.id == id &&
      other.tag == tag &&
      other.name == name &&
      other.focus == focus &&
      listEquals(other.exercises, exercises);

  @override
  int get hashCode => Object.hash(id, tag, name, focus, Object.hashAll(exercises));
}

/// An editable, immutable copy of a whole plan. Every edit returns a new draft;
/// nothing is written until `PlanRepository.save`.
@immutable
class PlanDraft {
  const PlanDraft({
    this.routineId,
    this.name = '',
    this.mode = SchedulingMode.weekday,
    this.days = const [],
  });

  final String? routineId;
  final String name;
  final SchedulingMode mode;

  /// In weekday mode these are kept in [kWeekTags] order.
  final List<DraftDay> days;

  bool get isValid => name.trim().isNotEmpty && days.isNotEmpty;

  int get totalSets => days.fold(
      0, (sum, d) => sum + d.exercises.fold(0, (s, e) => s + e.sets));

  PlanDraft _with({String? name, SchedulingMode? mode, List<DraftDay>? days}) =>
      PlanDraft(
        routineId: routineId,
        name: name ?? this.name,
        mode: mode ?? this.mode,
        days: days ?? this.days,
      );

  PlanDraft _replaceDay(int i, DraftDay day) {
    final next = [...days];
    next[i] = day;
    return _with(days: next);
  }

  PlanDraft rename(String name) => _with(name: name);

  /// Turning a weekday on adds one day; turning it off removes only the LAST
  /// day with that tag (plans from v1.5 can hold several).
  PlanDraft toggleWeekday(String tag) {
    assert(kWeekTags.contains(tag));
    final last = days.lastIndexWhere((d) => d.tag == tag);
    if (last >= 0) return removeDay(last);
    final next = [...days, DraftDay.fresh(tag: tag)]..sort(_weekOrder);
    return _with(days: next);
  }

  PlanDraft removeDay(int dayIndex) =>
      _with(days: [...days]..removeAt(dayIndex));

  PlanDraft addRotatingDay() =>
      _with(days: [...days, DraftDay.fresh(tag: 'D${days.length + 1}')]);

  PlanDraft renameDay(int dayIndex, String name) =>
      _replaceDay(dayIndex, days[dayIndex].copyWith(name: name));

  PlanDraft addExercises(int dayIndex, List<PickedExercise> picked) => _replaceDay(
        dayIndex,
        days[dayIndex].copyWith(exercises: [
          ...days[dayIndex].exercises,
          for (final p in picked)
            DraftExercise(
              name: p.name,
              sets: p.sets,
              repsMin: p.repsMin,
              repsMax: p.repsMax,
              muscleGroup: p.muscleGroup,
            ),
        ]),
      );

  PlanDraft removeExercise(int dayIndex, int exerciseIndex) {
    final list = [...days[dayIndex].exercises]..removeAt(exerciseIndex);
    return _replaceDay(dayIndex, days[dayIndex].copyWith(exercises: list));
  }

  PlanDraft moveExercise(int dayIndex, int from, int to) {
    final list = [...days[dayIndex].exercises];
    final item = list.removeAt(from);
    list.insert(to.clamp(0, list.length), item);
    return _replaceDay(dayIndex, days[dayIndex].copyWith(exercises: list));
  }

  PlanDraft setSets(int dayIndex, int exerciseIndex, int sets) {
    final list = [...days[dayIndex].exercises];
    list[exerciseIndex] = list[exerciseIndex].copyWith(sets: sets.clamp(1, 20));
    return _replaceDay(dayIndex, days[dayIndex].copyWith(exercises: list));
  }

  /// Replaces the days with [template]'s; keeps the typed name if there is one.
  PlanDraft applyTemplate(RoutineTemplate template) => _with(
        name: name.trim().isEmpty ? template.name : name,
        mode: SchedulingMode.weekday,
        days: [
          for (final td in template.days)
            DraftDay.fresh(tag: td.tag, name: td.name, focus: td.focus, exercises: [
              for (final n in td.exercises)
                if (ExerciseLibrary.findByName(n) case final lib?)
                  DraftExercise(
                    name: lib.name,
                    sets: lib.defaultSets,
                    repsMin: lib.defaultRepsMin,
                    repsMax: lib.defaultRepsMax,
                    muscleGroup: lib.muscleGroup,
                  ),
            ]),
        ]..sort(_weekOrder),
      );

  @override
  bool operator ==(Object other) =>
      other is PlanDraft &&
      other.routineId == routineId &&
      other.name == name &&
      other.mode == mode &&
      listEquals(other.days, days);

  @override
  int get hashCode => Object.hash(routineId, name, mode, Object.hashAll(days));
}
