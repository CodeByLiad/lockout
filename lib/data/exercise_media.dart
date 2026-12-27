import 'package:flutter/foundation.dart';

import 'exercise_library.dart';
import 'exercise_animation_generated.dart';
import 'exercise_media_generated.dart';

/// Body regions the muscle map can highlight. Names match the polygon keys in
/// `muscle_polygons.dart` and the region strings in the generated data.
enum MuscleRegion {
  chest,
  obliques,
  abs,
  biceps,
  triceps,
  neck,
  frontDeltoids,
  forearm,
  abductors,
  adductors,
  quadriceps,
  calves,
  knees,
  trapezius,
  upperBack,
  lowerBack,
  backDeltoids,
  gluteal,
  hamstring,
}

/// Drawings, worked muscles and steps for one exercise.
@immutable
class ExerciseMediaInfo {
  const ExerciseMediaInfo({
    this.startAsset,
    this.endAsset,
    this.animationAsset,
    required this.primary,
    this.secondary = const {},
    this.steps = const [],
  });

  /// Start-pose drawing; null when there is no drawing.
  final String? startAsset;

  /// End-pose drawing; null when there is no drawing.
  final String? endAsset;

  /// Looping 3D demonstration (animated WebP); null when there is none.
  final String? animationAsset;
  final Set<MuscleRegion> primary;
  final Set<MuscleRegion> secondary;
  final List<String> steps;

  bool get hasDrawing => startAsset != null && endAsset != null;

  /// True when the primary muscles are mostly on the back of the body.
  bool get showsBack =>
      primary.any(_posterior.contains) && !primary.any(_anterior.contains);

  static const _posterior = {
    MuscleRegion.upperBack,
    MuscleRegion.lowerBack,
    MuscleRegion.trapezius,
    MuscleRegion.backDeltoids,
    MuscleRegion.gluteal,
    MuscleRegion.hamstring,
  };
  static const _anterior = {
    MuscleRegion.chest,
    MuscleRegion.abs,
    MuscleRegion.quadriceps,
    MuscleRegion.biceps,
  };
}

/// Offline lookup of Everkinetic drawings (CC BY-SA 4.0) and muscle data.
class ExerciseMedia {
  ExerciseMedia._();

  /// Catalog name -> Everkinetic id. Keep in sync with MAPPING in
  /// `tool/fetch_everkinetic.py`. Ids without a bundled drawing (see
  /// `assets/exercises/CREDITS.md`) still supply muscles and steps.
  static const Map<String, String> everkineticIdByName = {
    'Barbell Bench Press': '0042', 'Incline Barbell Bench Press': '0043',
    'Decline Barbell Bench Press': '0051', 'Dumbbell Bench Press': '0055',
    'Incline Dumbbell Press': '0080', 'Dumbbell Fly': '0056', 'Incline Dumbbell Fly': '0062',
    'Cable Crossover': '0048', 'Low Cable Fly': '0060', 'Pec Deck Machine': '0047',
    'Chest Press Machine': '0066', 'Push-Up': '0077', 'Decline Push-Up': '0075',
    'Diamond Push-Up': '0188', 'Chest Dip': '0054', 'Deadlift': '0099',
    'Barbell Row': '0298', 'T-Bar Row': '0029', 'Lat Pulldown': '0097',
    'Close-Grip Lat Pulldown': '0096', 'Straight-Arm Pulldown': '0092',
    'Seated Cable Row': '0025', 'Pull-Up': '0087', 'Chin-Up': '0089',
    'Neutral-Grip Pull-Up': '0090', 'Inverted Row': '0086', 'Back Extension': '0103',
    'Good Morning': '0101', 'Barbell Shrug': '0030', 'Dumbbell Shrug': '0005',
    'Overhead Press': '0004', 'Seated Dumbbell Shoulder Press': '0012',
    'Arnold Press': '0006', 'Dumbbell Shoulder Press': '0012',
    'Single-Arm Dumbbell Shoulder Press': '0038', 'Lateral Raise': '0018',
    'Front Raise': '0010', 'Rear Delt Fly': '0032', 'Upright Row': '0016',
    'Shoulder Press Machine': '0003', 'Barbell Curl': '0211', 'EZ-Bar Curl': '0226',
    'Dumbbell Curl': '0224', 'Alternating Dumbbell Curl': '0223', 'Hammer Curl': '0227',
    'Incline Dumbbell Curl': '0230', 'Preacher Curl': '0239', 'Concentration Curl': '0220',
    'Cable Curl': '0212', 'Spider Curl': '0245', 'Close-Grip Bench Press': '0049',
    'Triceps Pushdown': '0205', 'Rope Triceps Pushdown': '0206', 'Skull Crusher': '0183',
    'Dumbbell Overhead Extension': '0192', 'Triceps Kickback': '0204',
    'Triceps Dip': '0172', 'Bench Dip': '0162', 'Back Squat': '0122',
    'Front Squat': '0138', 'Leg Press': '0127', 'Hack Squat': '0123',
    'Walking Lunge': '0121', 'Reverse Lunge': '0129', 'Step-Up': '0137',
    'Leg Extension': '0142', 'Seated Leg Extension': '0142', 'Lying Leg Curl': '0117',
    'Seated Leg Curl': '0119', 'Romanian Deadlift': '0118', 'Glute Bridge': '0109',
    'Cable Kickback': '0112', 'Hip Abduction Machine': '0156',
    'Standing Calf Raise': '0281', 'Seated Calf Raise': '0279',
    'Dumbbell Calf Raise': '0283', 'Side Plank': '0113', 'Crunch': '0291',
    'Bicycle Crunch': '0289', 'Cable Crunch': '0288', 'Ab Wheel Rollout': '0285',
    'Lying Leg Raise': '0021', 'Superman': '0105', 'Reverse Curl': '0257',
    'Ankle Circles': '0270',
  };

  /// Hand-set muscles; these win over generated and group data.
  static const Map<String, (Set<MuscleRegion>, Set<MuscleRegion>)> _overrides = {
    'face pull': ({MuscleRegion.backDeltoids}, {MuscleRegion.trapezius}),
    'reverse pec deck': ({MuscleRegion.backDeltoids}, {}),
    'cable lateral raise': ({MuscleRegion.frontDeltoids}, {}),
    'dead bug': ({MuscleRegion.abs}, {}),
    'pallof press': ({MuscleRegion.obliques, MuscleRegion.abs}, {}),
    'plank': ({MuscleRegion.abs}, {}),
    'wrist curl': ({MuscleRegion.forearm}, {}),
    'reverse wrist curl': ({MuscleRegion.forearm}, {}),
    'overhead cable extension': ({MuscleRegion.triceps}, {}),
  };

  static const Map<String, Set<MuscleRegion>> _byGroup = {
    'Chest': {MuscleRegion.chest},
    'Back': {MuscleRegion.upperBack},
    'Shoulders': {MuscleRegion.frontDeltoids},
    'Biceps': {MuscleRegion.biceps},
    'Triceps': {MuscleRegion.triceps},
    'Legs': {MuscleRegion.quadriceps, MuscleRegion.hamstring},
    'Glutes': {MuscleRegion.gluteal},
    'Calves': {MuscleRegion.calves},
    'Core': {MuscleRegion.abs, MuscleRegion.obliques},
    'Forearms': {MuscleRegion.forearm},
  };

  static final Map<String, String> _idByLower = {
    for (final e in everkineticIdByName.entries) e.key.toLowerCase(): e.value,
  };

  static final Map<String, String> _animationByLower = {
    for (final e in kAnimationIdByName.entries)
      e.key.toLowerCase(): 'assets/exercises/3d/${e.value}.webp',
  };

  static final Map<String, MuscleRegion> _regionByName = {
    for (final r in MuscleRegion.values) r.name: r,
  };

  static ExerciseMediaInfo forName(String exerciseName) {
    final key = exerciseName.trim().toLowerCase();
    final id = _idByLower[key];
    final data = id == null ? null : kEverkineticData[id];
    final drawn = id != null && kEverkineticDrawingIds.contains(id);

    Set<MuscleRegion> primary;
    Set<MuscleRegion> secondary;
    List<String> steps = const [];
    if (data != null) {
      final rearDelt = key.contains('rear delt') ||
          key.contains('reverse pec deck') ||
          key.contains('face pull');
      primary = _regions(data.$1, rearDelt);
      secondary = _regions(data.$2, rearDelt)..removeAll(primary);
      steps = List.unmodifiable(data.$3);
    } else {
      primary = {...?_byGroup[ExerciseLibrary.groupFor(exerciseName.trim())]};
      secondary = {};
    }
    final override = _overrides[key];
    if (override != null) {
      primary = {...override.$1};
      secondary = {...override.$2};
    }

    return ExerciseMediaInfo(
      startAsset: drawn ? 'assets/exercises/$id-start.png' : null,
      endAsset: drawn ? 'assets/exercises/$id-end.png' : null,
      animationAsset: _animationByLower[key],
      primary: Set.unmodifiable(primary),
      secondary: Set.unmodifiable(secondary),
      steps: steps,
    );
  }

  static Set<MuscleRegion> _regions(List<String> names, bool rearDelt) {
    final out = <MuscleRegion>{};
    for (final n in names) {
      var r = _regionByName[n];
      if (r == null) continue;
      if (rearDelt && r == MuscleRegion.frontDeltoids) {
        r = MuscleRegion.backDeltoids;
      }
      out.add(r);
    }
    return out;
  }
}
