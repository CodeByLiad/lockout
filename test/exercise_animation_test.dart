import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/data/exercise_animation_generated.dart';
import 'package:lockout/data/exercise_library.dart';
import 'package:lockout/data/exercise_media.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('library exercise resolves to its 3D clip', () {
    final m = ExerciseMedia.forName('Barbell Bench Press');
    expect(m.animationAsset, 'assets/exercises/3d/barbell-bench-press.webp');
  });

  test('custom exercise has no 3D clip', () {
    expect(ExerciseMedia.forName('My own move').animationAsset, isNull);
  });

  test('every mapped name is a library exercise', () {
    for (final n in kAnimationIdByName.keys) {
      expect(ExerciseLibrary.findByName(n), isNotNull, reason: n);
    }
  });

  test('every clip an exercise points at is bundled', () async {
    expect(kAnimationIdByName.length, greaterThanOrEqualTo(100));
    for (final n in kAnimationIdByName.keys) {
      final asset = ExerciseMedia.forName(n).animationAsset!;
      final data = await rootBundle.load(asset);
      expect(data.lengthInBytes, greaterThan(5000), reason: asset);
    }
  });
}
