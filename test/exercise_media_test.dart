import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/data/exercise_library.dart';
import 'package:lockout/data/exercise_media.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('mapped exercise has both drawings and chest as primary', () {
    final m = ExerciseMedia.forName('Incline Dumbbell Press');
    expect(m.hasDrawing, isTrue);
    expect(m.startAsset, 'assets/exercises/0080-start.png');
    expect(m.endAsset, 'assets/exercises/0080-end.png');
    expect(m.primary, contains(MuscleRegion.chest));
    expect(m.steps, isNotEmpty);
  });

  test('lookup ignores case and surrounding spaces', () {
    expect(ExerciseMedia.forName('  incline dumbbell press ').hasDrawing, isTrue);
  });

  test('unmapped catalog exercise falls back to its muscle group', () {
    final m = ExerciseMedia.forName('Dead Bug');
    expect(m.hasDrawing, isFalse);
    expect(m.primary, {MuscleRegion.abs});
  });

  test('catalog exercise outside the table uses its group', () {
    final m = ExerciseMedia.forName('Face Pull');
    expect(m.primary, {MuscleRegion.backDeltoids});
    expect(m.secondary, {MuscleRegion.trapezius});
  });

  test('custom exercise has no drawing and no highlight', () {
    final m = ExerciseMedia.forName('Hamstring Exercise (Ask Physio)');
    expect(m.hasDrawing, isFalse);
    expect(m.primary, isEmpty);
  });

  test('back exercises choose the back view', () {
    expect(ExerciseMedia.forName('T-Bar Row').showsBack, isTrue);
    expect(ExerciseMedia.forName('Barbell Bench Press').showsBack, isFalse);
  });

  test('rear delt exercises use the back deltoids', () {
    final m = ExerciseMedia.forName('Rear Delt Fly');
    expect(m.primary, contains(MuscleRegion.backDeltoids));
    expect(m.primary, isNot(contains(MuscleRegion.frontDeltoids)));
  });

  test('mapped exercise without an upstream drawing keeps muscle data', () {
    final m = ExerciseMedia.forName('Lat Pulldown');
    expect(m.hasDrawing, isFalse);
    expect(m.primary, contains(MuscleRegion.upperBack));
    expect(m.steps, isNotEmpty);
  });

  test('every mapped name exists in the catalog', () {
    for (final n in ExerciseMedia.everkineticIdByName.keys) {
      expect(ExerciseLibrary.findByName(n), isNotNull, reason: n);
    }
  });

  test('most mapped exercises have drawings', () {
    final drawn = ExerciseMedia.everkineticIdByName.keys
        .where((n) => ExerciseMedia.forName(n).hasDrawing)
        .length;
    expect(drawn, greaterThanOrEqualTo(60));
  });

  test('every drawing an exercise points at is bundled', () async {
    for (final n in ExerciseMedia.everkineticIdByName.keys) {
      final m = ExerciseMedia.forName(n);
      if (!m.hasDrawing) continue;
      for (final asset in [m.startAsset!, m.endAsset!]) {
        final data = await rootBundle.load(asset);
        expect(data.lengthInBytes, greaterThan(1000), reason: asset);
      }
    }
  });

  test('licence ships with the drawings', () async {
    final text =
        await rootBundle.loadString('assets/exercises/LICENSE-everkinetic.txt');
    expect(text, contains('Attribution-ShareAlike'));
  });
}
